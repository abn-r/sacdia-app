import 'route_names.dart';

final RegExp _scoreEntryPath =
    RegExp(r'^/camporee-events/\d+/sections/\d+/score$');

/// The camporee judge inbox and its score capture, and nothing else of
/// camporees: a pastor, coordinator or supervisor without a club can be a
/// judge. [path] comes resolved, without query or trailing slash.
bool isCamporeeJudgePath(String path) =>
    path == RouteNames.camporeeJudgeAssignments ||
    _scoreEntryPath.hasMatch(path);
