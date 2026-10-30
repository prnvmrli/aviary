import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:aviary_api/models.dart';

import '../../data/packages_repository.dart';

sealed class PackageDetailState {
  const PackageDetailState();
}

class PackageDetailLoading extends PackageDetailState {
  const PackageDetailLoading();
}

class PackageDetailLoaded extends PackageDetailState {
  const PackageDetailLoaded(this.data, {this.accessRequested = false});

  final WebapiDetailView data;
  final bool accessRequested;

  PackageDetailLoaded copyWith({
    WebapiDetailView? data,
    bool? accessRequested,
  }) {
    return PackageDetailLoaded(
      data ?? this.data,
      accessRequested: accessRequested ?? this.accessRequested,
    );
  }
}

class PackageDetailError extends PackageDetailState {
  const PackageDetailError(this.message);

  final String message;
}

class PackageDetailCubit extends Cubit<PackageDetailState> {
  PackageDetailCubit(this._packagesRepository)
    : super(const PackageDetailLoading());

  final PackagesRepository _packagesRepository;

  Future<void> load({required String name, required String version}) async {
    emit(const PackageDetailLoading());
    try {
      final result = await _packagesRepository.fetchPackage(name, version);
      emit(PackageDetailLoaded(result));
    } catch (error) {
      emit(PackageDetailError(error.toString()));
    }
  }

  Future<bool> requestAccess({
    required String packageName,
    String? notes,
  }) async {
    final current = state;
    if (current is! PackageDetailLoaded) return false;
    try {
      await _packagesRepository.requestAccess(
        packageName: packageName,
        notes: notes,
      );
      emit(current.copyWith(accessRequested: true));
      return true;
    } catch (_) {
      return false;
    }
  }
}
