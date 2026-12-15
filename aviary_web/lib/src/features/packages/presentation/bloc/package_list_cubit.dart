import 'package:aviary_api/models.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/packages_repository.dart';

sealed class PackageListState {
  const PackageListState();
}

class PackageListLoading extends PackageListState {
  const PackageListLoading({this.previous});

  /// What was on screen before this load, kept visible while it runs.
  final ListApi? previous;
}

class PackageListLoaded extends PackageListState {
  const PackageListLoaded(this.data);

  final ListApi data;
}

class PackageListError extends PackageListState {
  const PackageListError(this.message);

  final String message;
}

class PackageListCubit extends Cubit<PackageListState> {
  PackageListCubit(this._packagesRepository)
    : super(const PackageListLoading());

  final PackagesRepository _packagesRepository;

  /// Id of the newest load; older responses that arrive later are dropped.
  int _latestLoad = 0;

  Future<void> load({
    required int size,
    required int page,
    String? searchQuery,
    String? visibility,
    String? access,
    String? sort,
  }) async {
    final loadId = ++_latestLoad;
    final current = state;
    emit(
      PackageListLoading(
        previous: switch (current) {
          PackageListLoaded(:final data) => data,
          PackageListLoading(:final previous) => previous,
          PackageListError() => null,
        },
      ),
    );
    try {
      final result = await _packagesRepository.fetchPackages(
        size: size,
        page: page,
        query: searchQuery,
        visibility: visibility,
        access: access,
        sort: sort,
      );
      if (isClosed || loadId != _latestLoad) return;
      emit(PackageListLoaded(result));
    } catch (error) {
      if (isClosed || loadId != _latestLoad) return;
      emit(PackageListError(error.toString()));
    }
  }

  Future<bool> requestAccess({required String packageName}) async {
    try {
      await _packagesRepository.requestAccess(packageName: packageName);
      final current = state;
      if (current is PackageListLoaded) {
        final data = current.data;
        var flippedFromNone = false;
        final updatedPackages = [
          for (final pkg in data.packages)
            if (pkg.name == packageName)
              () {
                flippedFromNone = pkg.access == null || pkg.access == 'none';
                return ListApiPackage(
                  pkg.name,
                  pkg.description,
                  pkg.tags,
                  pkg.latest,
                  pkg.updatedAt,
                  visibility: pkg.visibility,
                  access: 'requested',
                );
              }()
            else
              pkg,
        ];
        final counts = data.counts;
        final updatedCounts = counts == null
            ? null
            : ListAccessCounts(
                all: counts.all,
                active: counts.active,
                requestable: flippedFromNone && counts.requestable > 0
                    ? counts.requestable - 1
                    : counts.requestable,
              );
        if (isClosed) return true;
        emit(
          PackageListLoaded(
            ListApi(data.count, updatedPackages, counts: updatedCounts),
          ),
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}
