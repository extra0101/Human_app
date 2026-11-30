import 'dart:typed_data';

typedef PlanningCommand = Object? Function(Object);
typedef PlanningRunner = Future<Object?> Function(Object);
typedef PlanningAssets = (Uint8List, Uint8List, Uint8List);

Future<PlanningRunner> startPlanningWorker(
  PlanningAssets assets,
  Future<PlanningCommand> Function(PlanningAssets) initialize,
) async {
  final execute = await initialize(assets);
  return (command) async {
    await Future<void>.delayed(Duration.zero);
    return execute(command);
  };
}
