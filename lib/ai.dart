// "احسبلي": a food estimate from Firebase AI Logic (Gemini Developer API backend, free on Spark).
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';

import 'fit_logic.dart';

const aiModel = 'gemini-3.8-flash';

GenerativeModel? _model;

GenerativeModel _get() => _model ??= FirebaseAI.googleAI().generativeModel(
      model: aiModel,
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        temperature: 0.2,
        responseSchema: Schema.object(properties: {
          'items': Schema.array(
            items: Schema.object(properties: {
              't': Schema.string(),
              'unit': Schema.string(),
              'kcal': Schema.number(),
              'p': Schema.number(),
            }),
          ),
        }),
      ),
    );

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
  final res = await _get().generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 25));
  final j = jsonDecode(res.text ?? '');
  final items = j is Map && j['items'] is List ? j['items'] as List : const [];
  final out = [
    for (final x in items)
      if (x is Map && '${x['t'] ?? ''}'.trim().isNotEmpty)
        MealLine('${x['t']}'.trim(), '${x['unit'] ?? ''}'.trim(), 1, (x['kcal'] is num ? (x['kcal'] as num).toDouble() : 0), (x['p'] is num ? (x['p'] as num).toDouble() : 0)),
  ];
  if (out.isEmpty) throw StateError('empty');
  return out;
}
