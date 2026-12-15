import 'package:aviary_api/models.dart';

import '../../../core/network/api_client.dart';

class PackagesRepository {
  PackagesRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<ListApi> fetchPackages({
    int size = 15,
    int page = 0,
    String? query,
    String? visibility,
    String? access,
    String? sort,
  }) async {
    final response = await _apiClient.get(
      '/webapi/packages',
      queryParameters: {
        'size': '$size',
        'page': '$page',
        if (query != null && query.isNotEmpty) 'q': query,
        if (visibility != null && visibility.isNotEmpty)
          'visibility': visibility,
        if (access != null && access.isNotEmpty) 'access': access,
        if (sort != null && sort.isNotEmpty) 'sort': sort,
      },
    );
    return ListApi.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<WebapiDetailView> fetchPackage(String name, String version) async {
    final response = await _apiClient.get('/webapi/package/$name/$version');
    return WebapiDetailView.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> requestAccess({
    required String packageName,
    String? notes,
  }) async {
    final response = await _apiClient.post(
      '/webapi/packages/$packageName/request-access',
      body: {if (notes != null && notes.isNotEmpty) 'notes': notes},
    );
    return response['data'] as Map<String, dynamic>;
  }
}
