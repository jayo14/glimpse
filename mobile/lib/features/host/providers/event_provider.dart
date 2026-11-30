import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/event_model.dart';
import '../repositories/event_repository.dart';

final eventRepositoryProvider = Provider((ref) => EventRepository());

final eventProvider = AsyncNotifierProvider<EventNotifier, EventModel?>(() {
  return EventNotifier();
});

final eventStatsProvider =
    AsyncNotifierProvider<EventStatsNotifier, EventStats?>(() {
  return EventStatsNotifier();
});

final eventsProvider =
    AsyncNotifierProvider<EventsNotifier, List<EventModel>?>(() {
  return EventsNotifier();
});

class EventNotifier extends AsyncNotifier<EventModel?> {
  late final EventRepository _eventRepository;

  @override
  Future<EventModel?> build() async {
    _eventRepository = ref.watch(eventRepositoryProvider);
    return null;
  }

  void setEvent(EventModel event) {
    state = AsyncValue.data(event);
  }

  Future<void> createEvent(Map<String, dynamic> data) async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(() async {
      return await _eventRepository.createEvent(data);
    });
    state = result;
    if (result.hasError) {
      throw result.error!;
    }
  }

  Future<void> addCollaborator(String eventId, String email) async {
    await _eventRepository.addCollaborator(eventId, email);
  }

  Future<void> uploadPhoto(
    String eventId,
    File file, {
    String roleType = 'PHOTOGRAPHER',
  }) async {
    await _eventRepository.uploadPhoto(eventId, file, roleType: roleType);
    await ref.read(eventStatsProvider.notifier).load(eventId);
  }
}

class EventsNotifier extends AsyncNotifier<List<EventModel>?> {
  late final EventRepository _eventRepository;

  @override
  Future<List<EventModel>?> build() async {
    _eventRepository = ref.watch(eventRepositoryProvider);
    return null;
  }

  Future<List<EventModel>?> load() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_eventRepository.fetchEvents);
    return state.value;
  }
}

class EventStatsNotifier extends AsyncNotifier<EventStats?> {
  late final EventRepository _eventRepository;

  @override
  Future<EventStats?> build() async {
    _eventRepository = ref.watch(eventRepositoryProvider);
    return null;
  }

  Future<EventStats?> load(String eventId) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => _eventRepository.fetchStats(eventId),
    );
    return state.value;
  }

  void clear() {
    state = const AsyncValue.data(null);
  }
}
