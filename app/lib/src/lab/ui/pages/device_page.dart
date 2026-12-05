/// Device: what the vibration hardware reports, and how the current
/// message is adapted to it.
library;

import 'package:material_ui/material_ui.dart';

import '../../../domain/device_capabilities.dart';
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../lab_widgets.dart';

class DevicePage extends StatelessWidget {
  const DevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Device')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([lab, lab.player]),
          builder: (context, _) {
            final caps = lab.capabilities;
            final request = lab.requestFor(lab.message);
            String yes(bool v) => v ? 'Yes' : 'No';
            final rows = <(String, String)>[
              ('Platform', caps.platform.name),
              ('System', caps.osVersion.isEmpty ? 'Unknown' : caps.osVersion),
              ('Vibration motor', yes(caps.hasActuator)),
              ('Simulator / emulator', yes(caps.isSimulator)),
              ('Strength control', yes(caps.amplitudeControl)),
              (
                'Frequency range',
                switch (caps.frequency) {
                  final f? =>
                    '${f.minHz.round()}–${f.maxHz.round()} Hz'
                        '${f.resonantHz != null ? ', resonant ${f.resonantHz!.round()} Hz' : ''}',
                  null => 'Not reported',
                },
              ),
              (
                'Envelope limits',
                switch (caps.envelope) {
                  final e? =>
                    '${e.maxControlPoints} points, '
                        '${e.minControlPointMs}–${e.maxControlPointMs} ms each, '
                        '${e.maxDurationMs} ms total',
                  null => 'Not supported',
                },
              ),
              ('Sharpness (iOS)', yes(caps.sharpnessControl)),
            ];
            return PageBody(
              children: [
                const LabHeading('Reported hardware'),
                Panel(
                  child: Column(
                    children: [
                      for (final (k, v) in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: HlSpace.xs,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: Text(k)),
                              Expanded(
                                child: Text(
                                  v,
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const LabHeading('Adaptation of the current message'),
                Panel(child: SupportTable(request: request)),
                if (request.fallbackReason case final why?) ...[
                  const SizedBox(height: HlSpace.sm),
                  Muted(why),
                ],
                if (lab.player.lastDetail case final d?) ...[
                  const LabHeading('Last native reply'),
                  Muted(d),
                ],
                const SizedBox(height: HlSpace.lg),
                const Muted(
                  'These are software capability reports and playback '
                  'requests. Whether a pulse is felt can only be confirmed '
                  'by a person holding a real phone.',
                ),
                const SizedBox(height: HlSpace.md),
                OutlinedButton.icon(
                  onPressed: lab.playback.refreshCapabilities,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Check again'),
                ),
                if (caps.platform == HapticPlatform.none)
                  const Padding(
                    padding: EdgeInsets.only(top: HlSpace.md),
                    child: Muted('No native haptic adapter on this host.'),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
