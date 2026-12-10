class City {
  final String code;
  final String nameAr;
  final String nameEn;
  final String region;
  final String? provinceAr;
  final String? provinceEn;
  final List<String> synonyms;
  final int sortOrder;

  const City({
    required this.code,
    required this.nameAr,
    required this.nameEn,
    required this.region,
    this.provinceAr,
    this.provinceEn,
    this.synonyms = const [],
    this.sortOrder = 0,
  });

  /// Short/common Arabic names that must match the whole string (Pass 1)
  /// rather than substring containment inside phrases like "جامعة أم القرى".
  static const Set<String> exactOnlyCodes = {
    'qura',
    'badr',
    'thar',
    'darb',
    'baish',
    'lith',
    'ais',
    'haql',
    'aqiq',
    'qilwah',
    'bariq',
    'damad',
  };

  bool get isOther => code == 'other';

  String label({required bool english}) {
    if (english && nameEn.trim().isNotEmpty) return nameEn.trim();
    if (nameAr.trim().isNotEmpty) return nameAr.trim();
    return nameEn.trim();
  }

  String? subtitle({required bool english}) {
    if (isOther) return null;
    final raw = english ? provinceEn : provinceAr;
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty || trimmed == label(english: english)) return null;
    return trimmed;
  }

  /// Normalises Arabic/English city strings so orthography differences
  /// (`أ/إ/آ`, `ة/ه`, `ى/ي`, diacritics, punctuation) compare uniformly.
  static String normalizeSearch(String value) {
    var clean = value.trim().toLowerCase();
    if (clean.isEmpty) return '';

    clean = clean
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ٱ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return clean;
  }

  String searchBlob() => normalizeSearch(
        '$nameAr $nameEn $code $region ${provinceAr ?? ''} ${provinceEn ?? ''} ${synonyms.join(' ')}',
      );

  bool matchesQuery(String rawQuery) {
    final q = normalizeSearch(rawQuery);
    if (q.isEmpty) return true;
    return searchBlob().contains(q);
  }

  /// Resolves an existing user's [cityCode] or legacy free-text [location]
  /// against [cities]. Never auto-matches `other` from free text.
  static City? findByCodeOrText(
    List<City> cities, {
    String? cityCode,
    String? location,
  }) {
    final normalizedCode = cityCode?.trim().toLowerCase() ?? '';
    if (normalizedCode.isNotEmpty) {
      for (final c in cities) {
        if (c.code.toLowerCase() == normalizedCode) return c;
      }
    }

    final normalizedLoc = normalizeSearch(location ?? '');
    if (normalizedLoc.isEmpty) return null;

    final candidates = <({City city, String needle})>[];

    for (final city in cities) {
      if (city.isOther) continue;
      if (normalizedLoc == city.code.toLowerCase()) return city;

      final allowContainment = !exactOnlyCodes.contains(city.code);
      final forms = <String>[city.nameAr, city.nameEn, ...city.synonyms];
      for (final rawForm in forms) {
        final needle = normalizeSearch(rawForm);
        if (needle.isEmpty) continue;
        if (normalizedLoc == needle) return city;
        if (allowContainment && needle.length >= 3) {
          candidates.add((city: city, needle: needle));
        }
      }
    }

    candidates.sort((a, b) {
      final lenDiff = b.needle.length.compareTo(a.needle.length);
      return lenDiff != 0 ? lenDiff : a.city.sortOrder.compareTo(b.city.sortOrder);
    });

    for (final c in candidates) {
      final escaped = RegExp.escape(c.needle);
      final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(c.needle);
      final String body;
      if (isArabic && c.needle.startsWith('ال') && c.needle.length > 4) {
        final stem = RegExp.escape(c.needle.substring(2));
        body = '(?:(?:[وبفكل])?$escaped|لل$stem)';
      } else if (isArabic) {
        body = '(?:[وبفكل])?$escaped';
      } else {
        body = escaped;
      }
      final pattern = RegExp('(?:^|\\s)$body(?:\\s|\$)');
      if (pattern.hasMatch(normalizedLoc)) {
        return c.city;
      }
    }

    return null;
  }

  factory City.fromJson(Map<String, dynamic> json) {
    final rawSynonyms = json['synonyms'];
    final synonyms = <String>[];
    if (rawSynonyms is List) {
      for (final item in rawSynonyms) {
        final s = item?.toString().trim() ?? '';
        if (s.isNotEmpty) synonyms.add(s);
      }
    }

    return City(
      code: json['code']?.toString() ?? '',
      nameAr: json['name_ar']?.toString() ?? '',
      nameEn: json['name_en']?.toString() ?? '',
      region: json['region']?.toString() ?? 'central',
      provinceAr: _nullable(json['province_ar']),
      provinceEn: _nullable(json['province_en']),
      synonyms: synonyms,
      sortOrder: _asInt(json['sort_order']),
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'name_ar': nameAr,
        'name_en': nameEn,
        'region': region,
        'province_ar': provinceAr,
        'province_en': provinceEn,
        'synonyms': synonyms,
        'sort_order': sortOrder,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is City && other.code == code);

  @override
  int get hashCode => code.hashCode;

  static const _pRiyadhAr = 'منطقة الرياض';
  static const _pRiyadhEn = 'Riyadh Province';
  static const _pQassimAr = 'منطقة القصيم';
  static const _pQassimEn = 'Al-Qassim Province';
  static const _pMakkahAr = 'منطقة مكة المكرمة';
  static const _pMakkahEn = 'Makkah Province';
  static const _pMadinahAr = 'منطقة المدينة المنورة';
  static const _pMadinahEn = 'Madinah Province';
  static const _pEasternAr = 'المنطقة الشرقية';
  static const _pEasternEn = 'Eastern Province';
  static const _pTabukAr = 'منطقة تبوك';
  static const _pTabukEn = 'Tabuk Province';
  static const _pHailAr = 'منطقة حائل';
  static const _pHailEn = 'Hail Province';
  static const _pJoufAr = 'منطقة الجوف';
  static const _pJoufEn = 'Al-Jouf Province';
  static const _pBordersAr = 'منطقة الحدود الشمالية';
  static const _pBordersEn = 'Northern Borders Province';
  static const _pAsirAr = 'منطقة عسير';
  static const _pAsirEn = 'Asir Province';
  static const _pJazanAr = 'منطقة جازان';
  static const _pJazanEn = 'Jazan Province';
  static const _pNajranAr = 'منطقة نجران';
  static const _pNajranEn = 'Najran Province';
  static const _pBahaAr = 'منطقة الباحة';
  static const _pBahaEn = 'Al-Baha Province';

  /// Complete bundled offline catalog matching `SaudiCitySeeder` across all
  /// 13 Saudi administrative provinces + `other` so pickers work identically
  /// offline and before `/mobile/cities` arrives.
  static const List<City> bundledSaudiCities = [
    // Major hubs
    City(code: 'riyadh', nameAr: 'الرياض', nameEn: 'Riyadh', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الرياض', 'riyadh', 'ar riyad'], sortOrder: 10),
    City(code: 'jeddah', nameAr: 'جدة', nameEn: 'Jeddah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['جدة', 'جده', 'jeddah', 'jiddah'], sortOrder: 20),
    City(code: 'dammam', nameAr: 'الدمام', nameEn: 'Dammam', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['الدمام', 'dammam', 'ad dammam'], sortOrder: 30),
    City(code: 'khobar', nameAr: 'الخبر', nameEn: 'Khobar', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['الخبر', 'khobar', 'al khobar', 'al-khobar'], sortOrder: 40),
    City(code: 'mecca', nameAr: 'مكة المكرمة', nameEn: 'Makkah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['مكة', 'مكة المكرمة', 'مكه', 'mecca', 'makkah'], sortOrder: 50),
    City(code: 'medina', nameAr: 'المدينة المنورة', nameEn: 'Madinah', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['المدينة', 'المدينة المنورة', 'medina', 'madinah', 'al madinah'], sortOrder: 60),
    City(code: 'dhahran', nameAr: 'الظهران', nameEn: 'Dhahran', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['الظهران', 'dhahran', 'dharan'], sortOrder: 70),
    City(code: 'taif', nameAr: 'الطائف', nameEn: 'Taif', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['الطائف', 'taif', 'at taif'], sortOrder: 80),
    City(code: 'abha', nameAr: 'أبها', nameEn: 'Abha', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['أبها', 'ابها', 'abha'], sortOrder: 90),
    City(code: 'khamis_mushait', nameAr: 'خميس مشيط', nameEn: 'Khamis Mushait', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['خميس مشيط', 'khamis mushait'], sortOrder: 100),
    City(code: 'tabuk', nameAr: 'تبوك', nameEn: 'Tabuk', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['تبوك', 'tabuk'], sortOrder: 110),
    City(code: 'buraidah', nameAr: 'بريدة', nameEn: 'Buraidah', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['بريدة', 'بريده', 'buraidah', 'buraydah'], sortOrder: 120),
    City(code: 'ahsa', nameAr: 'الأحساء', nameEn: 'Al-Ahsa', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['الأحساء', 'الاحساء', 'الهفوف', 'المبرز', 'ahsa', 'al ahsa', 'hofuf', 'mubarraz'], sortOrder: 130),
    City(code: 'jubail', nameAr: 'الجبيل', nameEn: 'Jubail', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['الجبيل', 'jubail', 'al jubail'], sortOrder: 140),
    City(code: 'hail', nameAr: 'حائل', nameEn: 'Hail', region: 'northern', provinceAr: _pHailAr, provinceEn: _pHailEn, synonyms: ['حائل', 'حايل', 'hail'], sortOrder: 150),
    City(code: 'jazan', nameAr: 'جازان', nameEn: 'Jazan', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['جازان', 'جيزان', 'jazan', 'jizan'], sortOrder: 160),
    City(code: 'najran', nameAr: 'نجران', nameEn: 'Najran', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['نجران', 'najran'], sortOrder: 170),
    City(code: 'yanbu', nameAr: 'ينبع', nameEn: 'Yanbu', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['ينبع', 'yanbu'], sortOrder: 180),
    City(code: 'qatif', nameAr: 'القطيف', nameEn: 'Qatif', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['القطيف', 'qatif', 'al qatif'], sortOrder: 190),
    City(code: 'hafar_albatin', nameAr: 'حفر الباطن', nameEn: 'Hafar Al-Batin', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['حفر الباطن', 'hafar al batin', 'hafr al batin'], sortOrder: 200),
    City(code: 'kharj', nameAr: 'الخرج', nameEn: 'Al-Kharj', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الخرج', 'kharj', 'al kharj'], sortOrder: 210),
    City(code: 'baha', nameAr: 'الباحة', nameEn: 'Al-Baha', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['الباحة', 'baha', 'al baha'], sortOrder: 220),
    City(code: 'arar', nameAr: 'عرعر', nameEn: 'Arar', region: 'northern', provinceAr: _pBordersAr, provinceEn: _pBordersEn, synonyms: ['عرعر', 'arar'], sortOrder: 230),
    City(code: 'sakaka', nameAr: 'سكاكا', nameEn: 'Sakaka', region: 'northern', provinceAr: _pJoufAr, provinceEn: _pJoufEn, synonyms: ['سكاكا', 'sakaka'], sortOrder: 240),
    City(code: 'neom', nameAr: 'نيوم', nameEn: 'NEOM', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['نيوم', 'neom'], sortOrder: 250),
    City(code: 'unaizah', nameAr: 'عنيزة', nameEn: 'Unaizah', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['عنيزة', 'عنيزه', 'unaizah'], sortOrder: 260),
    City(code: 'qassim', nameAr: 'القصيم', nameEn: 'Al-Qassim', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['القصيم', 'qassim', 'al qassim'], sortOrder: 270),
    City(code: 'jouf', nameAr: 'الجوف', nameEn: 'Al-Jouf', region: 'northern', provinceAr: _pJoufAr, provinceEn: _pJoufEn, synonyms: ['الجوف', 'jouf', 'al jouf'], sortOrder: 280),
    City(code: 'alula', nameAr: 'العلا', nameEn: 'AlUla', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['العلا', 'alula', 'al ula'], sortOrder: 290),
    City(code: 'diriyah', nameAr: 'الدرعية', nameEn: 'Diriyah', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الدرعية', 'diriyah'], sortOrder: 300),
    // Riyadh Province
    City(code: 'majmaah', nameAr: 'المجمعة', nameEn: 'Al-Majmaah', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['المجمعة', 'majmaah'], sortOrder: 310),
    City(code: 'dawadmi', nameAr: 'الدوادمي', nameEn: 'Al-Dawadmi', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الدوادمي', 'dawadmi'], sortOrder: 320),
    City(code: 'zulfi', nameAr: 'الزلفي', nameEn: 'Al-Zulfi', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الزلفي', 'zulfi'], sortOrder: 330),
    City(code: 'shaqra', nameAr: 'شقراء', nameEn: 'Shaqra', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['شقراء', 'shaqra'], sortOrder: 340),
    City(code: 'afif', nameAr: 'عفيف', nameEn: 'Afif', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['عفيف', 'afif'], sortOrder: 350),
    City(code: 'quwayiyah', nameAr: 'القويعية', nameEn: 'Al-Quwayiyah', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['القويعية', 'quwayiyah'], sortOrder: 360),
    City(code: 'wadi_aldawasir', nameAr: 'وادي الدواسر', nameEn: 'Wadi Al-Dawasir', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['وادي الدواسر', 'wadi al dawasir'], sortOrder: 370),
    City(code: 'aflaj', nameAr: 'الأفلاج', nameEn: 'Al-Aflaj', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الأفلاج', 'ليلى', 'aflaj'], sortOrder: 380),
    City(code: 'muzahmiyah', nameAr: 'المزاحمية', nameEn: 'Al-Muzahmiyah', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['المزاحمية', 'muzahmiyah'], sortOrder: 390),
    City(code: 'dilam', nameAr: 'الدلم', nameEn: 'Al-Dilam', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الدلم', 'dilam'], sortOrder: 400),
    City(code: 'hawta_bani_tamim', nameAr: 'حوطة بني تميم', nameEn: 'Howtat Bani Tamim', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['حوطة بني تميم', 'hawta bani tamim'], sortOrder: 410),
    City(code: 'sulayyil', nameAr: 'السليل', nameEn: 'As-Sulayyil', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['السليل', 'sulayyil'], sortOrder: 420),
    City(code: 'rumah', nameAr: 'رماح', nameEn: 'Rumah', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['رماح', 'rumah'], sortOrder: 430),
    City(code: 'huraymila', nameAr: 'حريملاء', nameEn: 'Huraymila', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['حريملاء', 'huraymila'], sortOrder: 440),
    City(code: 'thadiq', nameAr: 'ثادق', nameEn: 'Thadiq', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['ثادق', 'thadiq'], sortOrder: 450),
    City(code: 'ghat', nameAr: 'الغاط', nameEn: 'Al-Ghat', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الغاط', 'ghat'], sortOrder: 460),
    City(code: 'hariq', nameAr: 'الحريق', nameEn: 'Al-Hariq', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['الحريق', 'hariq'], sortOrder: 470),
    City(code: 'marat', nameAr: 'مرات', nameEn: 'Marat', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['مرات', 'marat'], sortOrder: 480),
    City(code: 'dirma', nameAr: 'ضرما', nameEn: 'Dhurma', region: 'central', provinceAr: _pRiyadhAr, provinceEn: _pRiyadhEn, synonyms: ['ضرما', 'dhurma', 'dirma'], sortOrder: 490),
    // Qassim Province
    City(code: 'rass', nameAr: 'الرس', nameEn: 'Ar Rass', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['الرس', 'rass', 'ar rass'], sortOrder: 500),
    City(code: 'bukayriyah', nameAr: 'البكيرية', nameEn: 'Al-Bukayriyah', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['البكيرية', 'bukayriyah'], sortOrder: 510),
    City(code: 'badaya', nameAr: 'البدائع', nameEn: 'Al-Badayea', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['البدائع', 'badaya'], sortOrder: 520),
    City(code: 'mithnab', nameAr: 'المذنب', nameEn: 'Al-Mithnab', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['المذنب', 'mithnab'], sortOrder: 530),
    City(code: 'riyadh_alkhabra', nameAr: 'رياض الخبراء', nameEn: 'Riyadh Al-Khabra', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['رياض الخبراء', 'riyadh al khabra'], sortOrder: 540),
    City(code: 'uyun_aljawa', nameAr: 'عيون الجواء', nameEn: 'Uyun Al-Jawa', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['عيون الجواء', 'uyun al jawa'], sortOrder: 550),
    City(code: 'asyah', nameAr: 'الأسياح', nameEn: 'Al-Asyah', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['الأسياح', 'asyah'], sortOrder: 560),
    City(code: 'nabhaniyah', nameAr: 'النبهانية', nameEn: 'Al-Nabhaniyah', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['النبهانية', 'nabhaniyah'], sortOrder: 570),
    City(code: 'shamasiah', nameAr: 'الشماسية', nameEn: 'Ash-Shimasiyah', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['الشماسية', 'shamasiah'], sortOrder: 580),
    City(code: 'uqlat_alsuqur', nameAr: 'عقلة الصقور', nameEn: 'Uqlat As-Suqur', region: 'central', provinceAr: _pQassimAr, provinceEn: _pQassimEn, synonyms: ['عقلة الصقور', 'uqlat al suqur'], sortOrder: 590),
    // Makkah Province
    City(code: 'rabigh', nameAr: 'رابغ', nameEn: 'Rabigh', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['رابغ', 'rabigh'], sortOrder: 600),
    City(code: 'thuwal', nameAr: 'ثول', nameEn: 'Thuwal', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['ثول', 'thuwal'], sortOrder: 610),
    City(code: 'kaec', nameAr: 'مدينة الملك عبدالله الاقتصادية', nameEn: 'King Abdullah Economic City', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['مدينة الملك عبدالله الاقتصادية', 'kaec'], sortOrder: 620),
    City(code: 'qunfudhah', nameAr: 'القنفذة', nameEn: 'Al-Qunfudhah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['القنفذة', 'qunfudhah'], sortOrder: 630),
    City(code: 'lith', nameAr: 'الليث', nameEn: 'Al-Lith', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['الليث', 'lith'], sortOrder: 640),
    City(code: 'khulais', nameAr: 'خليص', nameEn: 'Khulais', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['خليص', 'khulais'], sortOrder: 650),
    City(code: 'jumum', nameAr: 'الجموم', nameEn: 'Al-Jumum', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['الجموم', 'jumum'], sortOrder: 660),
    City(code: 'bahrah', nameAr: 'بحرة', nameEn: 'Bahrah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['بحرة', 'bahrah'], sortOrder: 670),
    City(code: 'khurmah', nameAr: 'الخرمة', nameEn: 'Al-Khurmah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['الخرمة', 'khurmah'], sortOrder: 680),
    City(code: 'turbah', nameAr: 'تربة', nameEn: 'Turbah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['تربة', 'turbah'], sortOrder: 690),
    City(code: 'ranyah', nameAr: 'رنية', nameEn: 'Ranyah', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['رنية', 'ranyah'], sortOrder: 700),
    City(code: 'kamil', nameAr: 'الكامل', nameEn: 'Al-Kamil', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['الكامل', 'kamil'], sortOrder: 710),
    City(code: 'adham', nameAr: 'أضم', nameEn: 'Adham', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['أضم', 'adham'], sortOrder: 720),
    City(code: 'maysan', nameAr: 'ميسان', nameEn: 'Maysan', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['ميسان', 'maysan'], sortOrder: 730),
    City(code: 'muwayh', nameAr: 'المويه', nameEn: 'Al-Muwayh', region: 'western', provinceAr: _pMakkahAr, provinceEn: _pMakkahEn, synonyms: ['المويه', 'muwayh'], sortOrder: 740),
    // Madinah Province
    City(code: 'badr', nameAr: 'بدر', nameEn: 'Badr', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['بدر', 'badr'], sortOrder: 750),
    City(code: 'khaybar', nameAr: 'خيبر', nameEn: 'Khaybar', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['خيبر', 'khaybar'], sortOrder: 760),
    City(code: 'mahd_aldhahab', nameAr: 'مهد الذهب', nameEn: 'Mahd Al-Dhahab', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['مهد الذهب', 'mahd al dhahab'], sortOrder: 770),
    City(code: 'hinakiyah', nameAr: 'الحناكية', nameEn: 'Al-Hinakiyah', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['الحناكية', 'hinakiyah'], sortOrder: 780),
    City(code: 'ais', nameAr: 'العيص', nameEn: 'Al-Ais', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['العيص', 'ais'], sortOrder: 790),
    City(code: 'wadi_alfara', nameAr: 'وادي الفرع', nameEn: 'Wadi Al-Fara', region: 'western', provinceAr: _pMadinahAr, provinceEn: _pMadinahEn, synonyms: ['وادي الفرع', 'wadi al fara'], sortOrder: 800),
    // Eastern Province
    City(code: 'khafji', nameAr: 'الخفجي', nameEn: 'Khafji', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['الخفجي', 'khafji'], sortOrder: 810),
    City(code: 'ras_tanura', nameAr: 'رأس تنورة', nameEn: 'Ras Tanura', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['رأس تنورة', 'ras tanura'], sortOrder: 820),
    City(code: 'abqaiq', nameAr: 'بقيق', nameEn: 'Abqaiq', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['بقيق', 'abqaiq'], sortOrder: 830),
    City(code: 'saihat', nameAr: 'سيهات', nameEn: 'Saihat', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['سيهات', 'saihat'], sortOrder: 840),
    City(code: 'safwa', nameAr: 'صفوى', nameEn: 'Safwa', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['صفوى', 'safwa'], sortOrder: 850),
    City(code: 'tarout', nameAr: 'تاروت', nameEn: 'Tarout', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['تاروت', 'tarout'], sortOrder: 860),
    City(code: 'nairiyah', nameAr: 'النعيرية', nameEn: 'An-Nairiyah', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['النعيرية', 'nairiyah'], sortOrder: 870),
    City(code: 'qaryat_alulya', nameAr: 'قرية العليا', nameEn: 'Qaryat Al-Ulya', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['قرية العليا', 'qaryat al ulya'], sortOrder: 880),
    City(code: 'udayd', nameAr: 'العديد', nameEn: 'Al-Udayd', region: 'eastern', provinceAr: _pEasternAr, provinceEn: _pEasternEn, synonyms: ['العديد', 'udayd'], sortOrder: 890),
    // Northern provinces
    City(code: 'duba', nameAr: 'ضباء', nameEn: 'Duba', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['ضباء', 'duba'], sortOrder: 900),
    City(code: 'wajh', nameAr: 'الوجه', nameEn: 'Al-Wajh', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['الوجه', 'wajh'], sortOrder: 910),
    City(code: 'umluj', nameAr: 'أملج', nameEn: 'Umluj', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['أملج', 'umluj'], sortOrder: 920),
    City(code: 'haql', nameAr: 'حقل', nameEn: 'Haql', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['حقل', 'haql'], sortOrder: 930),
    City(code: 'tayma', nameAr: 'تيماء', nameEn: 'Tayma', region: 'northern', provinceAr: _pTabukAr, provinceEn: _pTabukEn, synonyms: ['تيماء', 'tayma'], sortOrder: 940),
    City(code: 'qurayyat', nameAr: 'القريات', nameEn: 'Al-Qurayyat', region: 'northern', provinceAr: _pJoufAr, provinceEn: _pJoufEn, synonyms: ['القريات', 'qurayyat'], sortOrder: 950),
    City(code: 'dumat_aljandal', nameAr: 'دومة الجندل', nameEn: 'Dumat Al-Jandal', region: 'northern', provinceAr: _pJoufAr, provinceEn: _pJoufEn, synonyms: ['دومة الجندل', 'dumat al jandal'], sortOrder: 960),
    City(code: 'tabarjal', nameAr: 'طبرجل', nameEn: 'Tabarjal', region: 'northern', provinceAr: _pJoufAr, provinceEn: _pJoufEn, synonyms: ['طبرجل', 'tabarjal'], sortOrder: 970),
    City(code: 'rafha', nameAr: 'رفحاء', nameEn: 'Rafha', region: 'northern', provinceAr: _pBordersAr, provinceEn: _pBordersEn, synonyms: ['رفحاء', 'rafha'], sortOrder: 980),
    City(code: 'turaif', nameAr: 'طريف', nameEn: 'Turaif', region: 'northern', provinceAr: _pBordersAr, provinceEn: _pBordersEn, synonyms: ['طريف', 'turaif'], sortOrder: 990),
    City(code: 'uwayqilah', nameAr: 'العويقيلة', nameEn: 'Al-Uwayqilah', region: 'northern', provinceAr: _pBordersAr, provinceEn: _pBordersEn, synonyms: ['العويقيلة', 'uwayqilah'], sortOrder: 1000),
    City(code: 'baqaa', nameAr: 'بقعاء', nameEn: 'Baqaa', region: 'northern', provinceAr: _pHailAr, provinceEn: _pHailEn, synonyms: ['بقعاء', 'baqaa'], sortOrder: 1010),
    City(code: 'ghazalah', nameAr: 'الغزالة', nameEn: 'Al-Ghazalah', region: 'northern', provinceAr: _pHailAr, provinceEn: _pHailEn, synonyms: ['الغزالة', 'ghazalah'], sortOrder: 1020),
    City(code: 'shinan', nameAr: 'الشنان', nameEn: 'Ash-Shinan', region: 'northern', provinceAr: _pHailAr, provinceEn: _pHailEn, synonyms: ['الشنان', 'shinan'], sortOrder: 1030),
    City(code: 'shamli', nameAr: 'الشملي', nameEn: 'Ash-Shamli', region: 'northern', provinceAr: _pHailAr, provinceEn: _pHailEn, synonyms: ['الشملي', 'shamli'], sortOrder: 1040),
    // Southern provinces
    City(code: 'bisha', nameAr: 'بيشة', nameEn: 'Bisha', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['بيشة', 'bisha'], sortOrder: 1050),
    City(code: 'muhayil', nameAr: 'محايل عسير', nameEn: 'Muhayil Asir', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['محايل', 'محايل عسير', 'muhayil'], sortOrder: 1060),
    City(code: 'namas', nameAr: 'النماص', nameEn: 'Al-Namas', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['النماص', 'namas'], sortOrder: 1070),
    City(code: 'tanomah', nameAr: 'تنومة', nameEn: 'Tanomah', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['تنومة', 'tanomah'], sortOrder: 1080),
    City(code: 'ahad_rufaidah', nameAr: 'أحد رفيدة', nameEn: 'Ahad Rufaidah', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['أحد رفيدة', 'ahad rufaidah'], sortOrder: 1090),
    City(code: 'sarat_abidah', nameAr: 'سراة عبيدة', nameEn: 'Sarat Abidah', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['سراة عبيدة', 'sarat abidah'], sortOrder: 1100),
    City(code: 'dhahran_aljanoub', nameAr: 'ظهران الجنوب', nameEn: 'Dhahran Al-Janoub', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['ظهران الجنوب', 'dhahran al janoub'], sortOrder: 1110),
    City(code: 'rijal_almaa', nameAr: 'رجال ألمع', nameEn: 'Rijal Almaa', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['رجال ألمع', 'rijal almaa'], sortOrder: 1120),
    City(code: 'majardah', nameAr: 'المجاردة', nameEn: 'Al-Majardah', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['المجاردة', 'majardah'], sortOrder: 1130),
    City(code: 'tathlith', nameAr: 'تثليث', nameEn: 'Tathlith', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['تثليث', 'tathlith'], sortOrder: 1140),
    City(code: 'balqarn', nameAr: 'بلقرن', nameEn: 'Balqarn', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['بلقرن', 'سبت العلايا', 'balqarn'], sortOrder: 1150),
    City(code: 'bariq', nameAr: 'بارق', nameEn: 'Bariq', region: 'southern', provinceAr: _pAsirAr, provinceEn: _pAsirEn, synonyms: ['بارق', 'bariq'], sortOrder: 1160),
    City(code: 'sabya', nameAr: 'صبيا', nameEn: 'Sabya', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['صبيا', 'sabya'], sortOrder: 1170),
    City(code: 'abu_arish', nameAr: 'أبو عريش', nameEn: 'Abu Arish', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['أبو عريش', 'abu arish'], sortOrder: 1180),
    City(code: 'samtah', nameAr: 'صامطة', nameEn: 'Samtah', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['صامطة', 'samtah'], sortOrder: 1190),
    City(code: 'ahad_almasarihah', nameAr: 'أحد المسارحة', nameEn: 'Ahad Al-Masarihah', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['أحد المسارحة', 'ahad al masarihah'], sortOrder: 1200),
    City(code: 'darb', nameAr: 'الدرب', nameEn: 'Al-Darb', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['الدرب', 'darb'], sortOrder: 1210),
    City(code: 'baish', nameAr: 'بيش', nameEn: 'Baish', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['بيش', 'baish'], sortOrder: 1220),
    City(code: 'damad', nameAr: 'ضمد', nameEn: 'Damad', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['ضمد', 'damad'], sortOrder: 1230),
    City(code: 'farasan', nameAr: 'فرسان', nameEn: 'Farasan', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['فرسان', 'farasan'], sortOrder: 1240),
    City(code: 'al_arda', nameAr: 'العارضة', nameEn: 'Al-Aridah', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['العارضة', 'al aridah'], sortOrder: 1250),
    City(code: 'al_dair', nameAr: 'الدائر', nameEn: 'Al-Dair', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['الدائر', 'بني مالك', 'al dair'], sortOrder: 1260),
    City(code: 'fayfa', nameAr: 'فيفاء', nameEn: 'Fayfa', region: 'southern', provinceAr: _pJazanAr, provinceEn: _pJazanEn, synonyms: ['فيفاء', 'فيفا', 'fayfa'], sortOrder: 1270),
    City(code: 'sharurah', nameAr: 'شرورة', nameEn: 'Sharurah', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['شرورة', 'sharurah'], sortOrder: 1280),
    City(code: 'hubuna', nameAr: 'حبونا', nameEn: 'Hubuna', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['حبونا', 'hubuna'], sortOrder: 1290),
    City(code: 'badr_aljanoub', nameAr: 'بدر الجنوب', nameEn: 'Badr Al-Janoub', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['بدر الجنوب', 'badr al janoub'], sortOrder: 1300),
    City(code: 'yadmah', nameAr: 'يدمة', nameEn: 'Yadamah', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['يدمة', 'yadamah'], sortOrder: 1310),
    City(code: 'thar', nameAr: 'ثار', nameEn: 'Thar', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['ثار', 'thar'], sortOrder: 1320),
    City(code: 'khubash', nameAr: 'خباش', nameEn: 'Khubash', region: 'southern', provinceAr: _pNajranAr, provinceEn: _pNajranEn, synonyms: ['خباش', 'khubash'], sortOrder: 1330),
    City(code: 'baljurashi', nameAr: 'بلجرشي', nameEn: 'Baljurashi', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['بلجرشي', 'baljurashi'], sortOrder: 1340),
    City(code: 'mandaq', nameAr: 'المندق', nameEn: 'Al-Mandaq', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['المندق', 'mandaq'], sortOrder: 1350),
    City(code: 'mikhwa', nameAr: 'المخواة', nameEn: 'Al-Mikhwa', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['المخواة', 'mikhwa'], sortOrder: 1360),
    City(code: 'aqiq', nameAr: 'العقيق', nameEn: 'Al-Aqiq', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['العقيق', 'aqiq'], sortOrder: 1370),
    City(code: 'qilwah', nameAr: 'قلوة', nameEn: 'Qilwah', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['قلوة', 'qilwah'], sortOrder: 1380),
    City(code: 'qura', nameAr: 'القرى', nameEn: 'Al-Qura', region: 'southern', provinceAr: _pBahaAr, provinceEn: _pBahaEn, synonyms: ['القرى', 'qura'], sortOrder: 1390),
    City(code: 'other', nameAr: 'أخرى / خارج السعودية', nameEn: 'Other / Outside Saudi Arabia', region: 'other', synonyms: ['أخرى', 'اخرى', 'خارج السعودية', 'other', 'outside saudi arabia', 'international'], sortOrder: 9999),
  ];
}

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

String? _nullable(dynamic value) {
  final str = value?.toString().trim();
  if (str == null || str.isEmpty) return null;
  return str;
}
