import 'dart:developer';

import 'package:dio/dio.dart';
import 'package:riverpod/riverpod.dart';

import '../../core/classes/passenger_class.dart';
import '../../core/networking/network_manager.dart';
import 'passengers_controller.dart';
import 'passengers_view_state.dart';

final passengersListControllerProvider = Provider.autoDispose.family<PassengersController, DateTime>((ref, date) {
  final notifier = ref.read(passengersViewStateProvider(date).notifier);
  final controller = PassengersController(ref: ref, viewState: notifier, date: date);
  ref.onDispose(controller.onDispose);
  Future.microtask(controller.onInit);
  return controller;
});

// Expose ONE provider for the whole view state (family by date) + autoDispose.
final passengersViewStateProvider = NotifierProvider.family<PassengersViewNotifier, PassengersViewState, DateTime>(PassengersViewNotifier.new);

