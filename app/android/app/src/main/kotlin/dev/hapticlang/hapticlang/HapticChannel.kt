package dev.hapticlang.hapticlang

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native side of `dev.hapticlang/haptics`.
 *
 * Renderers (chosen in Dart from the capability report, re-checked here):
 * - androidEnvelope: API 36 WaveformEnvelopeBuilder with a carrier frequency
 *   in Hz, validated against VibratorFrequencyProfile and
 *   VibratorEnvelopeEffectInfo. Any mismatch falls back to createWaveform.
 * - androidAmplitude: createWaveform with per-segment amplitude
 *   (-1 = VibrationEffect.DEFAULT_AMPLITUDE).
 * - androidTiming: createWaveform with timings only.
 * API < 26 uses the deprecated timing-only vibrate(long[], -1).
 *
 * Every reply names the renderer actually applied. Cancel is token-scoped:
 * a stale token never stops a newer cue; a null token stops everything.
 */
class HapticChannel(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL)
    private val vibrator: Vibrator? = resolveVibrator(context)
    private var currentToken: Int? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "capabilities" -> result.success(capabilities())
            "play" -> play(call, result)
            "cancel" -> {
                cancel(call.argument<Number>("token")?.toInt())
                result.success(null)
            }
            "storageDirectory" -> result.success(context.filesDir.absolutePath)
            else -> result.notImplemented()
        }
    }

    /** Stops output for [token], or everything when [token] is null. */
    fun cancel(token: Int? = null) {
        if (token != null && token != currentToken) return
        currentToken = null
        vibrator?.cancel()
    }

    fun dispose() {
        cancel()
        channel.setMethodCallHandler(null)
    }

    private fun capabilities(): Map<String, Any?> {
        val v = vibrator
        val has = v?.hasVibrator() == true
        val caps = mutableMapOf<String, Any?>(
            "platform" to "android",
            "hasVibrator" to has,
            "amplitudeControl" to (has && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                v?.hasAmplitudeControl() == true),
            "sharpnessControl" to false,
            "isSimulator" to isEmulator(),
            "osVersion" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
        )
        if (!has || v == null) return caps
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val resonant = v.resonantFrequency
            if (!resonant.isNaN()) caps["resonantFrequencyHz"] = resonant.toDouble()
        }
        if (Build.VERSION.SDK_INT >= API_ENVELOPE) caps.putAll(envelopeCapabilities(v))
        return caps
    }

    @RequiresApi(API_ENVELOPE)
    private fun envelopeCapabilities(v: Vibrator): Map<String, Any?> {
        val out = mutableMapOf<String, Any?>()
        v.frequencyProfile?.let {
            out["minFrequencyHz"] = it.minFrequencyHz.toDouble()
            out["maxFrequencyHz"] = it.maxFrequencyHz.toDouble()
        }
        if (v.areEnvelopeEffectsSupported()) {
            val info = v.envelopeEffectInfo
            out["envelopeMaxControlPoints"] = info.maxSize
            out["envelopeMinControlPointMs"] = info.minControlPointDurationMillis.toInt()
            out["envelopeMaxControlPointMs"] = info.maxControlPointDurationMillis.toInt()
            out["envelopeMaxDurationMs"] = info.maxDurationMillis.toInt()
        }
        return out
    }

    private fun play(call: MethodCall, result: MethodChannel.Result) {
        val v = vibrator
        if (v == null || !v.hasVibrator()) {
            result.success(reply("unsupported", null, "No vibration motor on this phone."))
            return
        }
        val token = call.argument<Number>("token")?.toInt()
        val timings = call.argument<List<Number>>("timings")?.map { it.toLong() }
        val amplitudes = call.argument<List<Number>>("amplitudes")?.map { it.toInt() }
        val error = validate(timings, amplitudes)
        if (token == null || error != null || timings == null || amplitudes == null) {
            result.error("invalid_waveform", error ?: "Missing token.", null)
            return
        }

        v.cancel()
        currentToken = token
        val requested = call.argument<String>("renderer")
        var fallback: String? = null

        if (requested == RENDERER_ENVELOPE) {
            if (Build.VERSION.SDK_INT >= API_ENVELOPE) {
                val envelope = buildEnvelope(v, call)
                if (envelope.effect != null) {
                    v.vibrate(envelope.effect)
                    result.success(reply("requested", RENDERER_ENVELOPE, envelope.detail))
                    return
                }
                fallback = envelope.detail
            } else {
                fallback = "Envelope effects need Android 16."
            }
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            v.vibrate(timings.toLongArray(), NO_REPEAT)
            result.success(reply("requested", RENDERER_TIMING, join(fallback, "legacy timing")))
            return
        }

        val wantsStrength = requested == RENDERER_AMPLITUDE || requested == RENDERER_ENVELOPE
        val applied: String
        val effect = if (wantsStrength && v.hasAmplitudeControl()) {
            applied = RENDERER_AMPLITUDE
            VibrationEffect.createWaveform(
                timings.toLongArray(),
                amplitudes.map { if (it < 0) VibrationEffect.DEFAULT_AMPLITUDE else it }
                    .toIntArray(),
                NO_REPEAT,
            )
        } else {
            applied = RENDERER_TIMING
            if (wantsStrength) fallback = join(fallback, "No strength control.")
            VibrationEffect.createWaveform(timings.toLongArray(), NO_REPEAT)
        }
        v.vibrate(effect)
        result.success(reply("requested", applied, join(fallback, "createWaveform")))
    }

    private class EnvelopeResult(val effect: VibrationEffect?, val detail: String)

    /** Builds the envelope only if every point fits this motor's limits. */
    @RequiresApi(API_ENVELOPE)
    private fun buildEnvelope(v: Vibrator, call: MethodCall): EnvelopeResult {
        val profile = v.frequencyProfile
            ?: return EnvelopeResult(null, "No frequency profile.")
        if (!v.areEnvelopeEffectsSupported()) {
            return EnvelopeResult(null, "Envelope effects not supported.")
        }
        val info = v.envelopeEffectInfo
        val carrier = call.argument<Number>("carrierHz")?.toFloat()
            ?: return EnvelopeResult(null, "Missing carrier frequency.")
        val raw = call.argument<List<Map<String, Any?>>>("envelope")
            ?: return EnvelopeResult(null, "Missing envelope.")
        if (raw.isEmpty() || raw.size > info.maxSize) {
            return EnvelopeResult(null, "Envelope has ${raw.size} points; limit ${info.maxSize}.")
        }
        if (carrier < profile.minFrequencyHz || carrier > profile.maxFrequencyHz) {
            return EnvelopeResult(null, "Carrier $carrier Hz outside motor range.")
        }
        val builder = VibrationEffect.WaveformEnvelopeBuilder().setInitialFrequencyHz(carrier)
        var total = 0L
        for (p in raw) {
            val amp = (p["amplitude"] as? Number)?.toFloat()
            val hz = (p["frequencyHz"] as? Number)?.toFloat()
            val ms = (p["durationMs"] as? Number)?.toLong()
            if (amp == null || hz == null || ms == null) {
                return EnvelopeResult(null, "Malformed envelope point.")
            }
            if (amp < 0f || amp > 1f) return EnvelopeResult(null, "Amplitude out of range.")
            if (hz < profile.minFrequencyHz || hz > profile.maxFrequencyHz) {
                return EnvelopeResult(null, "Point frequency outside motor range.")
            }
            if (ms < info.minControlPointDurationMillis ||
                ms > info.maxControlPointDurationMillis
            ) {
                return EnvelopeResult(null, "Envelope step of $ms ms outside motor limits.")
            }
            total += ms
            builder.addControlPoint(amp, hz, ms)
        }
        if (total > info.maxDurationMillis) {
            return EnvelopeResult(null, "Envelope longer than motor limit.")
        }
        return try {
            EnvelopeResult(builder.build(), "Envelope at ${carrier.toInt()} Hz")
        } catch (e: IllegalArgumentException) {
            EnvelopeResult(null, "Envelope rejected: ${e.message}")
        }
    }

    private fun validate(timings: List<Long>?, amplitudes: List<Int>?): String? {
        if (timings == null || amplitudes == null) return "Missing arguments."
        if (timings.size != amplitudes.size) return "Length mismatch."
        if (timings.size < 2 || timings.size > MAX_ENTRIES) {
            return "Waveform must have 2..$MAX_ENTRIES entries."
        }
        if (timings.any { it < 0 || it > MAX_SEGMENT_MS }) return "Segment out of bounds."
        if (timings.sum() > MAX_TOTAL_MS) return "Waveform too long."
        if (amplitudes.any { it != DEFAULT_AMPLITUDE_WIRE && (it < 0 || it > MAX_AMPLITUDE) }) {
            return "Amplitude out of bounds."
        }
        return null
    }

    private fun reply(status: String, applied: String?, detail: String) =
        mapOf("status" to status, "applied" to applied, "detail" to detail)

    private fun join(a: String?, b: String) = if (a.isNullOrEmpty()) b else "$a $b"

    companion object {
        const val CHANNEL = "dev.hapticlang/haptics"
        private const val API_ENVELOPE = 36
        private const val NO_REPEAT = -1
        private const val DEFAULT_AMPLITUDE_WIRE = -1

        private const val RENDERER_ENVELOPE = "androidEnvelope"
        private const val RENDERER_AMPLITUDE = "androidAmplitude"
        private const val RENDERER_TIMING = "androidTiming"

        // Leading zero-length off entry plus up to 128 segments. Matches Dart
        // SequenceBounds (full messages); single cues stay well inside.
        private const val MAX_ENTRIES = 129
        private const val MAX_SEGMENT_MS = 2000L
        private const val MAX_TOTAL_MS = 30000L
        private const val MAX_AMPLITUDE = 255

        private fun isEmulator(): Boolean =
            Build.FINGERPRINT.startsWith("generic") ||
                Build.HARDWARE == "goldfish" ||
                Build.HARDWARE == "ranchu"

        private fun resolveVibrator(context: Context): Vibrator? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                context.getSystemService(VibratorManager::class.java)?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
    }
}
