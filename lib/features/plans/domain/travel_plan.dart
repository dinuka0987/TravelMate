import 'package:cloud_firestore/cloud_firestore.dart';

class TripStop {
  const TripStop({
    required this.id,
    required this.name,
    this.address = '',
    this.latitude,
    this.longitude,
    this.stayMinutes = 60,
    this.visited = false,
    this.notes = '',
    this.placeId = '',
  });
  final String id, name, address, notes, placeId;
  final double? latitude, longitude;
  final int stayMinutes;
  final bool visited;
  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite &&
      latitude!.abs() <= 90 &&
      longitude!.abs() <= 180;
  String get mapLocation =>
      hasCoordinates ? '$latitude,$longitude' : '$name, $address';
  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'stayMinutes': stayMinutes,
    'visited': visited,
    'notes': notes,
    'placeId': placeId,
  };
  factory TripStop.fromMap(Map<String, dynamic> data) => TripStop(
    id: data['id'] as String,
    name: data['name'] as String,
    address: data['address'] as String? ?? '',
    latitude: (data['latitude'] as num?)?.toDouble(),
    longitude: (data['longitude'] as num?)?.toDouble(),
    stayMinutes: data['stayMinutes'] as int? ?? 60,
    visited: data['visited'] == true,
    notes: data['notes'] as String? ?? '',
    placeId: data['placeId'] as String? ?? '',
  );
  TripStop withVisited(bool value) => TripStop(
    id: id,
    name: name,
    address: address,
    latitude: latitude,
    longitude: longitude,
    stayMinutes: stayMinutes,
    visited: value,
    notes: notes,
    placeId: placeId,
  );
}

class TravelPlan {
  const TravelPlan({
    required this.id,
    required this.title,
    required this.departure,
    this.notes = '',
    this.stops = const [],
    this.selected = false,
    this.listOrder,
  });
  static const maxStops = 20;
  final String id, title, notes;
  final DateTime departure;
  final List<TripStop> stops;
  final bool selected;
  final int? listOrder;
  static List<TravelPlan> ordered(List<TravelPlan> plans) {
    final positions = {for (var i = 0; i < plans.length; i++) plans[i].id: i};
    return [...plans]..sort((a, b) {
      final order = (a.listOrder ?? 1000).compareTo(b.listOrder ?? 1000);
      return order != 0 ? order : positions[a.id]!.compareTo(positions[b.id]!);
    });
  }

  int get visitedCount => stops.where((stop) => stop.visited).length;
  String get progress => stops.isNotEmpty && visitedCount == stops.length
      ? 'Completed'
      : visitedCount > 0
      ? 'In progress'
      : 'Planned';
  String get routeKey =>
      stops.map((s) => '${s.latitude},${s.longitude}').join(';');
  factory TravelPlan.fromMap(String id, Map<String, dynamic> data) =>
      TravelPlan(
        id: id,
        title: data['title'] as String,
        notes: data['notes'] as String? ?? '',
        selected: data['selected'] == true,
        listOrder: data['listOrder'] as int?,
        departure: (data['departure'] as Timestamp).toDate(),
        stops: (data['stops'] as List)
            .map((s) => TripStop.fromMap(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

class DrivingLeg {
  const DrivingLeg(this.seconds, this.meters);
  final double seconds, meters;
}

class DrivingEstimate {
  const DrivingEstimate(this.routeKey, this.legs, {this.geometry = const []});
  final String routeKey;
  final List<DrivingLeg> legs;
  final List<RoutePoint> geometry;
  double get seconds => legs.fold(0, (total, leg) => total + leg.seconds);
  double get meters => legs.fold(0, (total, leg) => total + leg.meters);
  List<DateTime> arrivals(TravelPlan plan) {
    if (routeKey != plan.routeKey || legs.length != plan.stops.length - 1) {
      throw const FormatException(
        'Recalculate the route after changing locations.',
      );
    }
    var time = plan.departure;
    final result = [time];
    for (var i = 0; i < legs.length; i++) {
      time = time.add(
        Duration(
          minutes: plan.stops[i].stayMinutes,
          seconds: legs[i].seconds.ceil(),
        ),
      );
      result.add(time);
    }
    return result;
  }
}

class RoutePoint {
  const RoutePoint(this.latitude, this.longitude);
  final double latitude, longitude;
}

String tripDuration(num seconds) {
  final minutes = (seconds / 60).ceil();
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return '${minutes ~/ 60} hr${rest == 0 ? '' : ' $rest min'}';
}

Uri stopDirections(TripStop stop, {TripStop? origin}) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'travelmode': 'driving',
      'destination': stop.mapLocation,
      if (origin != null) 'origin': origin.mapLocation,
    });
