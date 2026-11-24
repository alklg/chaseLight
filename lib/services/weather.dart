import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class WeatherCity {
  const WeatherCity(this.name, this.nameEn, this.lat, this.lon);

  final String name;
  final String nameEn;
  final double lat;
  final double lon;
}

/// 内置城市表。天气接口对精度要求不高，城市中心点足够。
const kCities = <WeatherCity>[
  WeatherCity('北京', 'Beijing', 39.9042, 116.4074),
  WeatherCity('上海', 'Shanghai', 31.2304, 121.4737),
  WeatherCity('广州', 'Guangzhou', 23.1291, 113.2644),
  WeatherCity('深圳', 'Shenzhen', 22.5431, 114.0579),
  WeatherCity('杭州', 'Hangzhou', 30.2741, 120.1551),
  WeatherCity('成都', 'Chengdu', 30.5728, 104.0668),
  WeatherCity('武汉', 'Wuhan', 30.5928, 114.3055),
  WeatherCity('西安', 'Xian', 34.3416, 108.9398),
  WeatherCity('南京', 'Nanjing', 32.0603, 118.7969),
  WeatherCity('重庆', 'Chongqing', 29.5630, 106.5516),
  WeatherCity('天津', 'Tianjin', 39.3434, 117.3616),
  WeatherCity('苏州', 'Suzhou', 31.2989, 120.5853),
  WeatherCity('长沙', 'Changsha', 28.2282, 112.9388),
  WeatherCity('郑州', 'Zhengzhou', 34.7466, 113.6254),
  WeatherCity('青岛', 'Qingdao', 36.0671, 120.3826),
  WeatherCity('沈阳', 'Shenyang', 41.8057, 123.4315),
  WeatherCity('大连', 'Dalian', 38.9140, 121.6147),
  WeatherCity('厦门', 'Xiamen', 24.4798, 118.0894),
  WeatherCity('福州', 'Fuzhou', 26.0745, 119.2965),
  WeatherCity('昆明', 'Kunming', 25.0389, 102.7183),
  WeatherCity('合肥', 'Hefei', 31.8206, 117.2272),
  WeatherCity('济南', 'Jinan', 36.6512, 117.1201),
  WeatherCity('哈尔滨', 'Harbin', 45.8038, 126.5350),
  WeatherCity('长春', 'Changchun', 43.8171, 125.3235),
  WeatherCity('石家庄', 'Shijiazhuang', 38.0428, 114.5149),
  WeatherCity('太原', 'Taiyuan', 37.8706, 112.5489),
  WeatherCity('南昌', 'Nanchang', 28.6820, 115.8579),
  WeatherCity('贵阳', 'Guiyang', 26.6470, 106.6302),
  WeatherCity('南宁', 'Nanning', 22.8170, 108.3665),
  WeatherCity('兰州', 'Lanzhou', 36.0611, 103.8343),
  WeatherCity('海口', 'Haikou', 20.0440, 110.1999),
  WeatherCity('乌鲁木齐', 'Urumqi', 43.8256, 87.6168),
  WeatherCity('拉萨', 'Lhasa', 29.6520, 91.1721),
  WeatherCity('银川', 'Yinchuan', 38.4872, 106.2309),
  WeatherCity('西宁', 'Xining', 36.6171, 101.7782),
  WeatherCity('呼和浩特', 'Hohhot', 40.8424, 111.7490),
];

WeatherCity cityByName(String? name) {
  if (name == null) return kCities.first;
  for (final c in kCities) {
    if (c.name == name) return c;
  }
  return kCities.first;
}

class WeatherNow {
  const WeatherNow({
    required this.city,
    required this.temp,
    required this.feelsLike,
    required this.code,
    required this.humidity,
    required this.wind,
    required this.precipProb,
    required this.uv,
    required this.max,
    required this.min,
    required this.updatedAt,
  });

  final String city;
  final double temp;
  final double feelsLike;
  final int code;
  final int humidity;
  final double wind;
  final int precipProb;
  final double uv;
  final double max;
  final double min;
  final DateTime updatedAt;

  /// WMO 天气代码 → 中文
  String get textZh {
    switch (code) {
      case 0:
        return '晴';
      case 1:
        return '大部晴朗';
      case 2:
        return '多云';
      case 3:
        return '阴';
      case 45:
      case 48:
        return '雾';
      case 51:
      case 53:
      case 55:
        return '毛毛雨';
      case 56:
      case 57:
        return '冻雨';
      case 61:
        return '小雨';
      case 63:
        return '中雨';
      case 65:
        return '大雨';
      case 66:
      case 67:
        return '冻雨';
      case 71:
        return '小雪';
      case 73:
        return '中雪';
      case 75:
        return '大雪';
      case 77:
        return '雪粒';
      case 80:
        return '阵雨';
      case 81:
        return '强阵雨';
      case 82:
        return '暴雨';
      case 85:
      case 86:
        return '阵雪';
      case 95:
        return '雷阵雨';
      case 96:
      case 99:
        return '雷暴伴冰雹';
      default:
        return '未知';
    }
  }

  /// WMO 天气代码 → English
  String get textEn {
    switch (code) {
      case 0:
        return 'Clear';
      case 1:
        return 'Mostly clear';
      case 2:
        return 'Partly cloudy';
      case 3:
        return 'Overcast';
      case 45:
      case 48:
        return 'Fog';
      case 51:
      case 53:
      case 55:
        return 'Drizzle';
      case 56:
      case 57:
        return 'Freezing drizzle';
      case 61:
        return 'Light rain';
      case 63:
        return 'Rain';
      case 65:
        return 'Heavy rain';
      case 66:
      case 67:
        return 'Freezing rain';
      case 71:
        return 'Light snow';
      case 73:
        return 'Snow';
      case 75:
        return 'Heavy snow';
      case 77:
        return 'Snow grains';
      case 80:
        return 'Showers';
      case 81:
        return 'Heavy showers';
      case 82:
        return 'Violent showers';
      case 85:
        return 'Snow showers';
      case 86:
        return 'Heavy snow showers';
      case 95:
        return 'Thunderstorm';
      case 96:
      case 99:
        return 'Thunderstorm with hail';
      default:
        return 'Unknown';
    }
  }

  IconData get icon {
    if (code == 0 || code == 1) return Icons.wb_sunny_rounded;
    if (code == 2) return Icons.wb_cloudy_rounded;
    if (code == 3) return Icons.cloud_rounded;
    if (code == 45 || code == 48) return Icons.foggy;
    if (code >= 51 && code <= 67) return Icons.grain_rounded;
    if (code >= 71 && code <= 86) return Icons.ac_unit_rounded;
    if (code >= 95) return Icons.thunderstorm_rounded;
    return Icons.wb_cloudy_rounded;
  }

  /// 一句生活建议。按「会不会影响出门」的优先级挑一条，
  /// 雨雪 > 温差 > 紫外线 > 风 > 温度舒适度。
  String get adviceZh {
    if (precipProb >= 60 || (code >= 61 && code <= 67)) {
      return '有雨，带伞';
    }
    if (code >= 71 && code <= 86) {
      return '有雪，路滑慢点';
    }
    if (code >= 95) {
      return '雷暴，别在外停留';
    }
    if (max - min >= 10) {
      return '温差 ${(max - min).round()}°，带外套';
    }
    if (uv >= 8) {
      return '紫外线强，防晒';
    }
    if (wind >= 30) {
      return '风大，骑车注意';
    }
    if (temp >= 33) {
      return '很热，多喝水';
    }
    if (temp <= 0) {
      return '零下，裹严实';
    }
    if (code == 45 || code == 48) {
      return '有雾，开车慢点';
    }
    if (temp >= 18 && temp <= 27 && precipProb < 30) {
      return '适合出门走走';
    }
    return '体感 ${feelsLike.round()}°';
  }

  String get adviceEn {
    if (precipProb >= 60 || (code >= 61 && code <= 67)) {
      return 'Rain — take an umbrella';
    }
    if (code >= 71 && code <= 86) {
      return 'Snow — watch your step';
    }
    if (code >= 95) {
      return "Thunderstorm — stay indoors";
    }
    if (max - min >= 10) {
      return 'Swing of ${(max - min).round()}° — bring a jacket';
    }
    if (uv >= 8) {
      return 'Strong UV — use sunscreen';
    }
    if (wind >= 30) {
      return 'Windy — careful on a bike';
    }
    if (temp >= 33) {
      return 'Hot — drink water';
    }
    if (temp <= 0) {
      return 'Below zero — bundle up';
    }
    if (code == 45 || code == 48) {
      return 'Foggy — drive slow';
    }
    if (temp >= 18 && temp <= 27 && precipProb < 30) {
      return 'Nice day for a walk';
    }
    return 'Feels like ${feelsLike.round()}°';
  }
}

class WeatherService {
  static WeatherNow? _cache;
  static String? _cacheCity;
  static DateTime? _cacheAt;

  /// 缓存 30 分钟：天气没必要每次进 App 都请求
  static bool get _fresh =>
      _cacheAt != null &&
      DateTime.now().difference(_cacheAt!) < const Duration(minutes: 30);

  static WeatherNow? get cached => _fresh ? _cache : null;

  /// 取当前位置。天气只要城市级精度，低精度又快又省电。
  static Future<Position?> locate() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      // 先用系统缓存的位置秒回，室内卫星信号差时 getCurrentPosition 会等很久
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null &&
            DateTime.now().difference(last.timestamp) <
                const Duration(minutes: 20)) {
          return last;
        }
      } catch (_) {}

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 12),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// 反查坐标对应的城市名。失败就返回 null，由调用方退回兜底文案。
  static Future<String?> cityNameAt(double lat, double lon) async {
    try {
      final list = await Geocoding().placemarkFromCoordinates(lat, lon);
      if (list.isEmpty) return null;
      final p = list.first;
      for (final c in [
        p.locality,
        p.subAdministrativeArea,
        p.administrativeArea,
        p.name,
      ]) {
        final v = (c ?? '').trim();
        if (v.isNotEmpty) return v;
      }
    } catch (_) {}
    return null;
  }

  static Future<WeatherNow> load(WeatherCity city, {bool force = false}) {
    return loadAt(city.lat, city.lon, city.name, force: force);
  }

  /// 按坐标取天气。GPS 拿到位置后直接走这里，不必先反查城市。
  static Future<WeatherNow> loadAt(
    double lat,
    double lon,
    String city, {
    bool force = false,
  }) async {
    if (!force && _fresh && _cacheCity == city && _cache != null) {
      return _cache!;
    }

    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat.toStringAsFixed(4),
      'longitude': lon.toStringAsFixed(4),
      'current':
          'temperature_2m,relative_humidity_2m,apparent_temperature,'
          'precipitation,weather_code,wind_speed_10m',
      'daily':
          'temperature_2m_max,temperature_2m_min,'
          'precipitation_probability_max,uv_index_max',
      'timezone': 'Asia/Shanghai',
      'forecast_days': '1',
    });

    final resp = await http.get(uri).timeout(const Duration(seconds: 12));
    if (resp.statusCode >= 400) {
      throw Exception('天气服务返回 ${resp.statusCode}');
    }

    final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final cur = j['current'] as Map<String, dynamic>;
    final daily = j['daily'] as Map<String, dynamic>;

    double pick(Map<String, dynamic> m, String k, [double fallback = 0]) {
      final list = m[k];
      if (list is List && list.isNotEmpty && list.first is num) {
        return (list.first as num).toDouble();
      }
      final v = m[k];
      return v is num ? v.toDouble() : fallback;
    }

    final now = WeatherNow(
      city: city,
      temp: pick(cur, 'temperature_2m'),
      feelsLike: pick(cur, 'apparent_temperature'),
      code: pick(cur, 'weather_code').round(),
      humidity: pick(cur, 'relative_humidity_2m').round(),
      wind: pick(cur, 'wind_speed_10m'),
      precipProb: pick(daily, 'precipitation_probability_max').round(),
      uv: pick(daily, 'uv_index_max'),
      max: pick(daily, 'temperature_2m_max'),
      min: pick(daily, 'temperature_2m_min'),
      updatedAt: DateTime.now(),
    );

    _cache = now;
    _cacheCity = city;
    _cacheAt = now.updatedAt;
    return now;
  }
}
