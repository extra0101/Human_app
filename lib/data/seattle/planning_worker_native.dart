import 'dart:isolate';

import 'planning_worker.dart'
    show PlanningAssets, PlanningCommand, PlanningRunner;

export 'planning_worker.dart'
    show PlanningAssets, PlanningCommand, PlanningRunner;

typedef _WorkerInit = (
  SendPort,
  TransferableTypedData,
  TransferableTypedData,
  TransferableTypedData,
  Future<PlanningCommand> Function(PlanningAssets),
);

const _timeout = Duration(seconds: 30);

Future<PlanningRunner> startPlanningWorker(
  PlanningAssets assets,
  Future<PlanningCommand> Function(PlanningAssets) initialize,
) async {
  final handshake = ReceivePort();
  try {
    final (schedule, restaurants, addresses) = assets;
    await Isolate.spawn(_start, (
      handshake.sendPort,
      TransferableTypedData.fromList([schedule]),
      TransferableTypedData.fromList([restaurants]),
      TransferableTypedData.fromList([addresses]),
      initialize,
    ));
    final reply = await handshake.first.timeout(_timeout);
    if (reply is! SendPort) throw reply as Exception;
    return (command) async {
      final response = ReceivePort();
      try {
        reply.send((response.sendPort, command));
        final result = await response.first.timeout(_timeout);
        if (result is Exception) throw result;
        return result;
      } finally {
        response.close();
      }
    };
  } finally {
    handshake.close();
  }
}

Future<void> _start(_WorkerInit init) async {
  final (reply, schedule, restaurants, addresses, initialize) = init;
  try {
    final execute = await initialize((
      schedule.materialize().asUint8List(),
      restaurants.materialize().asUint8List(),
      addresses.materialize().asUint8List(),
    ));
    final queue = ReceivePort();
    reply.send(queue.sendPort);
    queue.listen((message) {
      final (response, command) = message as (SendPort, Object);
      try {
        response.send(execute(command));
      } on Exception catch (error) {
        response.send(error);
      }
    });
  } on Exception catch (error) {
    reply.send(error);
  }
}
