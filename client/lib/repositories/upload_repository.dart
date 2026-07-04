import 'package:dio/dio.dart';
import '../core/constraints.dart';

class UploadRepository {
  final Dio _dio = Dio();

  Future<Map<String, dynamic>> uploadFile({
    required String token,
    required String filePath,
    required String fileName,
    required String mimeType,
    void Function(int sent, int total)? onProgress,
  }) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: fileName,
        contentType: DioMediaType.parse(mimeType),
      ),
    });

    final response = await _dio.post(
      '$baseUrl/upload',
      data: formData,
      options: Options(
        headers: {'x-auth-token': token},
      ),
      onSendProgress: onProgress,
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    } else {
      throw Exception('Upload failed');
    }
  }
}