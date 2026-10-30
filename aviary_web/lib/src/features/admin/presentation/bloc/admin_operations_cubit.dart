import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:aviary_api/models.dart';

import '../../../packages/data/packages_repository.dart';
import '../../data/admin_models.dart';
import '../../data/admin_repository.dart';

enum AdminOperationsStatus { initial, loading, success, failure }

class AdminOperationsState {
  const AdminOperationsState({
    this.status = AdminOperationsStatus.initial,
    this.stats,
    this.pendingRequests = const [],
    this.packages = const [],
    this.filterOrg,
    this.sortOldestFirst = true,
    this.actionInProgressId,
    this.errorMessage,
    this.noticeMessage,
  });

  final AdminOperationsStatus status;
  final AdminStats? stats;
  final List<AdminAccessRequest> pendingRequests;
  final List<ListApiPackage> packages;
  final String? filterOrg;
  final bool sortOldestFirst;
  final int? actionInProgressId;
  final String? errorMessage;
  final String? noticeMessage;

  List<AdminAccessRequest> get filteredRequests {
    var list = pendingRequests;
    if (filterOrg != null && filterOrg!.isNotEmpty && filterOrg != 'All') {
      list = list.where((r) {
        final emailDomain = r.userEmail.split('@').last.toLowerCase();
        return emailDomain.contains(filterOrg!.toLowerCase()) ||
            r.userEmail.toLowerCase().contains(filterOrg!.toLowerCase());
      }).toList();
    }
    final sorted = List<AdminAccessRequest>.from(list);
    if (sortOldestFirst) {
      sorted.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } else {
      sorted.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return sorted;
  }

  AdminOperationsState copyWith({
    AdminOperationsStatus? status,
    AdminStats? stats,
    List<AdminAccessRequest>? pendingRequests,
    List<ListApiPackage>? packages,
    String? filterOrg,
    bool? sortOldestFirst,
    int? actionInProgressId,
    String? errorMessage,
    String? noticeMessage,
    bool clearActionInProgress = false,
  }) {
    return AdminOperationsState(
      status: status ?? this.status,
      stats: stats ?? this.stats,
      pendingRequests: pendingRequests ?? this.pendingRequests,
      packages: packages ?? this.packages,
      filterOrg: filterOrg ?? this.filterOrg,
      sortOldestFirst: sortOldestFirst ?? this.sortOldestFirst,
      actionInProgressId: clearActionInProgress
          ? null
          : (actionInProgressId ?? this.actionInProgressId),
      errorMessage: errorMessage,
      noticeMessage: noticeMessage,
    );
  }
}

class AdminOperationsCubit extends Cubit<AdminOperationsState> {
  AdminOperationsCubit({
    required this.adminRepository,
    required this.packagesRepository,
  }) : super(const AdminOperationsState());

  final AdminRepository adminRepository;
  final PackagesRepository packagesRepository;

  Future<void> load() async {
    emit(state.copyWith(status: AdminOperationsStatus.loading));
    try {
      final results = await Future.wait([
        adminRepository.getAdminStats(),
        adminRepository.listAccessRequests(status: 'pending'),
        packagesRepository.fetchPackages(size: 100, visibility: 'all'),
      ]);

      final stats = results[0] as AdminStats;
      final requests = results[1] as List<AdminAccessRequest>;
      final listApi = results[2] as ListApi;

      emit(
        state.copyWith(
          status: AdminOperationsStatus.success,
          stats: stats,
          pendingRequests: requests,
          packages: listApi.packages,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: AdminOperationsStatus.failure,
          errorMessage: 'Failed to load admin operations: $e',
        ),
      );
    }
  }

  Future<bool> approveRequest(
    int id, {
    String tier = 'enterprise',
    int durationDays = 365,
  }) async {
    emit(state.copyWith(actionInProgressId: id));
    try {
      await adminRepository.approveAccessRequest(
        id,
        tier: tier,
        durationDays: durationDays,
      );

      final updatedRequests = state.pendingRequests
          .where((r) => r.id != id)
          .toList();
      final updatedStats = state.stats != null
          ? AdminStats(
              pendingApprovals: (state.stats!.pendingApprovals - 1).clamp(
                0,
                99999,
              ),
              activeSubscriptions: state.stats!.activeSubscriptions + 1,
              totalPackages: state.stats!.totalPackages,
              storageUsedBytes: state.stats!.storageUsedBytes,
              storageFormatted: state.stats!.storageFormatted,
              storageLimitFormatted: state.stats!.storageLimitFormatted,
              uptimePercentage: state.stats!.uptimePercentage,
            )
          : null;

      emit(
        state.copyWith(
          clearActionInProgress: true,
          pendingRequests: updatedRequests,
          stats: updatedStats,
          noticeMessage: 'Access request approved successfully.',
        ),
      );
      return true;
    } catch (e) {
      emit(
        state.copyWith(
          clearActionInProgress: true,
          errorMessage: 'Failed to approve access request: $e',
        ),
      );
      return false;
    }
  }

  Future<bool> declineRequest(int id) async {
    emit(state.copyWith(actionInProgressId: id));
    try {
      await adminRepository.declineAccessRequest(id);

      final updatedRequests = state.pendingRequests
          .where((r) => r.id != id)
          .toList();
      final updatedStats = state.stats != null
          ? AdminStats(
              pendingApprovals: (state.stats!.pendingApprovals - 1).clamp(
                0,
                99999,
              ),
              activeSubscriptions: state.stats!.activeSubscriptions,
              totalPackages: state.stats!.totalPackages,
              storageUsedBytes: state.stats!.storageUsedBytes,
              storageFormatted: state.stats!.storageFormatted,
              storageLimitFormatted: state.stats!.storageLimitFormatted,
              uptimePercentage: state.stats!.uptimePercentage,
            )
          : null;

      emit(
        state.copyWith(
          clearActionInProgress: true,
          pendingRequests: updatedRequests,
          stats: updatedStats,
          noticeMessage: 'Access request declined.',
        ),
      );
      return true;
    } catch (e) {
      emit(
        state.copyWith(
          clearActionInProgress: true,
          errorMessage: 'Failed to decline access request: $e',
        ),
      );
      return false;
    }
  }

  Future<bool> updatePackageTier(String packageName, String visibility) async {
    try {
      await adminRepository.updatePackageVisibility(packageName, visibility);

      final updatedPackages = state.packages.map((pkg) {
        if (pkg.name == packageName) {
          return ListApiPackage(
            pkg.name,
            pkg.description,
            pkg.tags,
            pkg.latest,
            pkg.updatedAt,
            visibility: visibility,
          );
        }
        return pkg;
      }).toList();

      emit(
        state.copyWith(
          packages: updatedPackages,
          noticeMessage:
              'Updated $packageName distribution tier to $visibility.',
        ),
      );
      return true;
    } catch (e) {
      emit(
        state.copyWith(errorMessage: 'Failed to update package visibility: $e'),
      );
      return false;
    }
  }

  void toggleSortOrder() {
    emit(state.copyWith(sortOldestFirst: !state.sortOldestFirst));
  }

  void setFilterOrg(String? org) {
    emit(state.copyWith(filterOrg: org));
  }
}
