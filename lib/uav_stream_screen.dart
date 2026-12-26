import 'package:flutter/material.dart';

import 'models/model_config.dart';
import 'theme/app_theme.dart';
import 'widgets/results_panel.dart';

/// Live UAV video stream viewport prepared for DJI Mobile SDK v5 integration.
class UavStreamScreen extends StatelessWidget {
  const UavStreamScreen({
    super.key,
    required this.model,
    required this.settings,
    this.onOpenLocalCamera,
  });

  final ModelConfig? model;
  final DetectorSettings settings;
  final VoidCallback? onOpenLocalCamera;

  @override
  Widget build(BuildContext context) {
    final activeModel = model;

    return Scaffold(
      backgroundColor: const Color(0xFF0E1410),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E1410),
        foregroundColor: Colors.white,
        title: const Text(
          'Live UAV Stream',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.hudSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.hudBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: Colors.amberAccent),
                    SizedBox(width: 6),
                    Text(
                      'DJI MSDKv5 · Waiting',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF151E18),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.hudBorder),
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: AppTheme.forestPrimary.withValues(
                                alpha: 0.22,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.forestPrimary.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                            ),
                            child: const Icon(
                              Icons.flight_takeoff,
                              color: Color(0xFF7CD99E),
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'No DJI aircraft stream connected',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            activeModel == null
                                ? 'Select a YOLO model in Model library, then connect a DJI controller via USB to start live leaf inspection.'
                                : 'Active model: ${activeModel.displayName}. Connect a DJI controller via USB once the MSDKv5 bridge is enabled.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                          if (onOpenLocalCamera != null) ...[
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: onOpenLocalCamera,
                              icon: const Icon(Icons.videocam_outlined),
                              label: const Text('Test with local camera'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              color: AppTheme.canvasLight,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: ResultsPanel(
                model: activeModel,
                acceleratorLabel: settings.accelerator.label,
                result: null,
                fps: 0,
                fpsLabel: 'Stream FPS',
                compact: true,
                emptyMessage:
                    'Live leaflet counts and latency will stream here once connected.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
