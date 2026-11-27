import 'dart:async';

import 'package:macromatrix/sync/backend.dart';
import 'package:macromatrix/ui/widgets/avatar_frame.dart';

/// Voor alle tests: supporterranden staan stil, zodat pumpAndSettle niet blijft wachten op een animatie die nooit
/// stopt. Een test die de beweging zelf nakijkt, zet [avatarFrameAnimations] tijdelijk weer aan.
/// Standaard zoals in de cloud met Open Food Facts aan (zoals de app tot 1.22 werkte); tests voor dit toestel of een
/// eigen server zetten [Backend] zelf anders.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  avatarFrameAnimations = false;
  Backend.debugReset(storage: Storage.cloud, off: true);
  Backend.debugCloudAvailable = true;
  await testMain();
}
