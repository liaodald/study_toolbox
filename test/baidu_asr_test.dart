import 'package:flutter_test/flutter_test.dart';

import 'package:study_toolbox/services/baidu_asr.dart';

void main() {
  test('buildTokenUrl 包含正确的鉴权参数', () {
    final url = BaiduAsr.buildTokenUrl(
      apiKey: 'my_api_key',
      secretKey: 'my_secret_key',
    );
    expect(url.scheme, 'https');
    expect(url.host, 'aip.baidubce.com');
    expect(url.path, '/oauth/2.0/token');
    expect(url.queryParameters['grant_type'], 'client_credentials');
    expect(url.queryParameters['client_id'], 'my_api_key');
    expect(url.queryParameters['client_secret'], 'my_secret_key');
  });

  test('parseResult 解析正常识别结果', () {
    final result = BaiduAsr.parseResult({
      'err_no': 0,
      'err_msg': 'success.',
      'result': ['你好世界'],
    });
    expect(result.error, isNull);
    expect(result.text, '你好世界');
  });

  test('parseResult 空结果返回空', () {
    final result = BaiduAsr.parseResult({
      'err_no': 0,
      'result': [],
    });
    expect(result.error, isNull);
    expect(result.text, isNull);
  });

  test('parseResult 错误返回错误信息', () {
    final result = BaiduAsr.parseResult({
      'err_no': 3301,
      'err_msg': 'speech quality error.',
    });
    expect(result.text, isNull);
    expect(result.error, contains('3301'));
  });
}
