// "احسبلي": a food estimate from Firebase AI Logic (Gemini Developer API backend, free on Spark).
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import 'fit_logic.dart';

/// Tried in order. flash-lite answers in ~10 s; gemini-3.8-flash was seen hanging for minutes
/// (2026-12-16), so it is only the fallback.
const aiModels = [('gemini-3.5-flash-lite', 25), ('gemini-3.8-flash', 30)];

final Map<String, GenerativeModel> _models = {};

GenerativeModel _get(String name) => _models[name] ??= FirebaseAI.googleAI().generativeModel(
      model: name,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        temperature: 0.2,
        thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.low), // fast answer (MINIMAL is not supported)
        // No responseSchema: it made answers ~3× slower (30 s vs 10 s). The prompt gives the format.
      ),
    );

double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// The lines for what was eaten (q = 1, kcal/p for that portion). Throws when AI Logic is off or offline.
Future<List<MealLine>> estimateFood(String text) async {
  final prompt = '''
انت بتقدّر سعرات وبروتين الأكل. الأكل: "$text"
قسّمه لأصناف. لكل صنف اعطي:
- t: اسم الصنف بالعربي (لهجة شامية بسيطة)
- unit: الكمية يلي أكلها، مثلاً "سندويشة" أو "نص كاسة"
- kcal: السعرات التقريبية لهالكمية كلها
- p: البروتين بالغرام لهالكمية كلها
اعتمد على الحصص المعتادة بالبيوت السورية والشامية. إذا ما انذكرت كمية، احسب حصة عادية.
رجّع JSON بس: {"items":[{"t":"...","unit":"...","kcal":0,"p":0}]}''';
  Object? last;
  for (final (name, secs) in aiModels) {
    try {
      final res = await _get(name).generateContent([Content.text(prompt)]).timeout(Duration(seconds: secs));
      final j = jsonDecode(res.text ?? '');
      final items = j is Map && j['items'] is List ? j['items'] as List : const [];
      final out = [
        for (final x in items)
          if (x is Map && '${x['t'] ?? ''}'.trim().isNotEmpty) MealLine('${x['t']}'.trim(), '${x['unit'] ?? ''}'.trim(), 1, _n(x['kcal']), _n(x['p'])),
      ];
      if (out.isNotEmpty) return out;
      last = StateError('empty');
    } catch (e) {
      debugPrint('tarteeb.ai[$name]: $e');
      last = e;
    }
  }
  throw last ?? StateError('no model');
}
