"""Align GTFS stop calls to trip shapes and encode shared route geometry."""

from bisect import bisect_right
from collections import defaultdict
from math import cos, radians

COORDINATE_SCALE = 1_000_000
MAX_STOP_OFFSET_METRES = 250
METRES_PER_DEGREE = 111_195


def shape_distance(value):
    return float(value) if value else None


def read_shapes(shape_rows, used_ids):
    grouped = defaultdict(list)
    for row in shape_rows:
        shape_id = row["shape_id"]
        if shape_id in used_ids:
            grouped[shape_id].append((
                int(row["shape_pt_sequence"]),
                float(row["shape_pt_lat"]),
                float(row["shape_pt_lon"]),
                shape_distance(row.get("shape_dist_traveled")),
            ))
    return {
        shape: [(lat, lon, distance) for _, lat, lon, distance in sorted(points)]
        for shape, points in grouped.items() if len(points) >= 2
    }


def encoded_points(shape):
    return [round(value * COORDINATE_SCALE) for lat, lon, _ in shape for value in (lat, lon)]


def interpolate(shape, progress):
    before = min(int(progress), len(shape) - 2)
    fraction = progress - before
    start, end = shape[before], shape[before + 1]
    return tuple(start[axis] + fraction * (end[axis] - start[axis]) for axis in range(2))


def squared_distance(point, other):
    longitude_scale = METRES_PER_DEGREE * cos(radians(point[0]))
    return ((point[0] - other[0]) * METRES_PER_DEGREE) ** 2 + (
        (point[1] - other[1]) * longitude_scale
    ) ** 2


def distance_anchors(shape_distances, stop_distances):
    if any(distance is None for distance in shape_distances + stop_distances):
        return None
    if (any(a > b for a, b in zip(shape_distances, shape_distances[1:])) or
            any(a > b for a, b in zip(stop_distances, stop_distances[1:])) or
            not shape_distances[0] <= stop_distances[0] <= stop_distances[-1] <= shape_distances[-1]):
        return None
    anchors = []
    for distance in stop_distances:
        before = bisect_right(shape_distances, distance) - 1
        if before == len(shape_distances) - 1:
            anchors.append(float(before))
        else:
            after = shape_distances[before + 1]
            anchors.append(before + (distance - shape_distances[before]) / (after - shape_distances[before]))
    return anchors


def project(point, start, end):
    longitude_scale = METRES_PER_DEGREE * cos(radians(point[0]))
    north = (end[0] - start[0]) * METRES_PER_DEGREE
    east = (end[1] - start[1]) * longitude_scale
    target_north = (point[0] - start[0]) * METRES_PER_DEGREE
    target_east = (point[1] - start[1]) * longitude_scale
    length_squared = north * north + east * east
    ratio = (target_north * north + target_east * east) / length_squared if length_squared else 0.0
    ratio = min(1.0, max(0.0, ratio))
    return ratio, (target_north - ratio * north) ** 2 + (target_east - ratio * east) ** 2


def ordered_projections(shape, stops):
    """Minimize stop-to-shape distance while preserving the GTFS call order."""
    segments = list(zip(shape, shape[1:]))
    layers = []
    for point in stops:
        previous = layers[-1] if layers else None
        earliest_best = None
        layer = []
        for index, (start, end) in enumerate(segments):
            ratio, offset = project(point, start, end)
            position = index + ratio
            if previous is None:
                layer.append((offset, position, None))
                continue
            if index:
                preceding = previous[index - 1]
                if earliest_best is None or preceding[0] < previous[earliest_best][0]:
                    earliest_best = index - 1
            parent = earliest_best
            same_segment = previous[index]
            if same_segment[1] <= position and (parent is None or same_segment[0] < previous[parent][0]):
                parent = index
            cost = float("inf") if parent is None else previous[parent][0] + offset
            layer.append((cost, position, parent))
        layers.append(layer)
    index = min(range(len(segments)), key=lambda j: layers[-1][j][0])
    if layers[-1][index][0] == float("inf"):
        return None
    result = []
    for layer in reversed(layers):
        _, position, index = layer[index]
        result.append(position)
    return result[::-1]


def shape_anchors(shape, stops, stop_distances):
    anchors = distance_anchors([point[2] for point in shape], stop_distances)
    if anchors is None or any(
            squared_distance(stop, interpolate(shape, anchor)) > 70 ** 2
            for stop, anchor in zip(stops, anchors)):
        anchors = ordered_projections(shape, stops)
    if anchors is None:
        return None
    return [
        round(anchor, 6) if squared_distance(stop, interpolate(shape, anchor)) <= MAX_STOP_OFFSET_METRES ** 2
        else None
        for stop, anchor in zip(stops, anchors)
    ]
