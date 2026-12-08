import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mediapipe_gallery/main.dart' show GalleryAssets;
import 'package:mediapipe_retrieval/mediapipe_retrieval.dart';

// TEST BRANCH ONLY (test/classroom-real-models): the real EmbeddingGemma 2
// models on a phone (Android emulator, iOS simulator), downloaded at test time
// and checked against their pinned SHA-256, with the same checks as the
// desktop real-model run: each question is closest to its answer, the Semantic
// Retriever returns the right record first for every query, and embeddings are
// 768-dimensional and L2-normalized. Prints one CLASSROOM_RESULT line with the
// timings and memory for the report.
//
// --dart-define=CLASSROOM_MODEL=embedding_gemma_2_text_vision (440M, default)
// or embedding_gemma_2 (740M).
const _modelName = String.fromEnvironment(
  'CLASSROOM_MODEL',
  defaultValue: 'embedding_gemma_2_text_vision',
);

// Google's Python API answers for the 440M model
// (packages/mediapipe-task-retrieval/test/fixtures/
// embedding_gemma_2_text_vision_reference.json, macOS arm64, MediaPipe 1.1.0).
const _documents = {
  'dog': 'A dog chases a ball across the park on a sunny afternoon.',
  'recipe':
      'Whisk the eggs with sugar, then fold in the flour to make the cake '
      'batter.',
  'budget':
      'The quarterly budget review moved the marketing spend into the next '
      'fiscal year.',
  'stars':
      'Astronomers photographed a spiral galaxy two hundred million light '
      'years away.',
  'bike':
      'Fixing a flat bicycle tire takes a patch kit, a pump and ten minutes.',
  'cat': 'The cat slept on the warm windowsill while rain tapped the glass.',
};
const _queries = {
  'A puppy playing fetch outside.': ('dog', 0.8175923),
  'How do I bake a cake?': ('recipe', 0.7762416),
  'Repairing a bicycle wheel.': ('bike', 0.8319527),
  'Pictures of distant galaxies.': ('stars', 0.8250635),
};

double _norm(List<double> v) => math.sqrt(v.fold(0.0, (s, x) => s + x * x));
double _ms(Stopwatch w) => w.elapsedMicroseconds / 1000;
Map<String, int> _mem() => {
  'rssMb': ProcessInfo.currentRss ~/ (1 << 20),
  'maxRssMb': ProcessInfo.maxRss ~/ (1 << 20),
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real EmbeddingGemma 2 ($_modelName) on this device', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final model = RetrievalModels.byName[_modelName]!;
      final is440 = model == RetrievalModels.embeddingGemma2TextVision;
      final out = <String, Object?>{
        'model': _modelName,
        'os': Platform.operatingSystem,
        'osVersion': Platform.operatingSystemVersion,
        'cpus': Platform.numberOfProcessors,
        'start': _mem(),
      };
      void report() => debugPrint('CLASSROOM_RESULT ${jsonEncode(out)}');
      try {
        final capabilities = await queryUniversalEmbedderCapabilities();
        out['supported'] = capabilities.isSupported;
        expect(
          capabilities.isSupported,
          isTrue,
          reason: '${capabilities.unavailableReasons}',
        );

        var w = Stopwatch()..start();
        final path = await GalleryAssets.downloadedModelPath(model);
        out['downloadMs'] = _ms(w);
        final file = File(path);
        out['modelBytes'] = await file.length();
        w = Stopwatch()..start();
        final digest = (await sha256.bind(file.openRead()).first).toString();
        out['sha256Ms'] = _ms(w);
        out['sha256'] = digest;
        expect(digest, model.sha256);

        w = Stopwatch()..start();
        final embedder = await UniversalEmbedder.create(
          UniversalEmbedderOptions(modelPath: path),
        );
        out['createMs'] = _ms(w);
        out['afterCreate'] = _mem();
        try {
          final vectors = <String, Embedding>{};
          final embedMs = <double>[];
          for (final text in [..._queries.keys, ..._documents.values]) {
            w = Stopwatch()..start();
            vectors[text] = (await embedder.embedText(text)).embeddings.single;
            embedMs.add(_ms(w));
          }
          out['firstEmbedMs'] = embedMs.first;
          out['embedMs'] = embedMs;
          out['meanEmbedMsAfterFirst'] =
              embedMs.skip(1).reduce((a, b) => a + b) / (embedMs.length - 1);
          out['afterEmbeds'] = _mem();
          final norms = <String, double>{};
          for (final MapEntry(key: text, value: e) in vectors.entries) {
            final v = e.floatEmbedding!;
            expect(v, hasLength(768), reason: text);
            norms[text] = _norm(v);
            expect(norms[text], closeTo(1, 1e-3), reason: '$text L2 norm');
          }
          out['dims'] = vectors.values.first.floatEmbedding!.length;
          out['minNorm'] = norms.values.reduce(math.min);
          out['maxNorm'] = norms.values.reduce(math.max);
          out['sample'] = vectors.values.first.floatEmbedding!.take(4).toList();

          // Each question is closest to its answer.
          final similarity = <String, Map<String, double>>{};
          for (final MapEntry(key: query, value: (answer, reference))
              in _queries.entries) {
            final row = {
              for (final MapEntry(key: id, value: doc) in _documents.entries)
                id: UniversalEmbedder.cosineSimilarity(
                  vectors[query]!,
                  vectors[doc]!,
                ),
            };
            similarity[query] = row;
            final best = row.entries.reduce((a, b) => a.value >= b.value ? a : b);
            expect(best.key, answer, reason: '$query: $row');
            if (is440) {
              expect(row[answer], closeTo(reference, 0.02), reason: query);
            }
          }
          out['similarity'] = similarity;

          w = Stopwatch()..start();
          final retriever = await SemanticRetriever.create(
            SemanticRetrieverOptions(embedder: embedder),
          );
          out['retrieverCreateMs'] = _ms(w);
          try {
            w = Stopwatch()..start();
            for (final MapEntry(key: id, value: text) in _documents.entries) {
              await retriever.insertDocument(id, text);
            }
            out['insert6DocsMs'] = _ms(w);
            final retrieveMs = <double>[];
            final top = <String, Object?>{};
            var correct = 0;
            for (final MapEntry(key: query, value: (answer, _))
                in _queries.entries) {
              w = Stopwatch()..start();
              final result = await retriever.retrieve(
                query,
                limit: 3,
                minSimilarity: 0,
              );
              retrieveMs.add(_ms(w));
              top[query] = [
                for (final r in result.records) [r.id, r.score],
              ];
              if (result.records.isNotEmpty && result.records.first.id == answer) {
                correct++;
              }
            }
            out['retrieveMs'] = retrieveMs;
            out['retrieved'] = top;
            out['retrieverCorrect'] = '$correct/${_queries.length}';
            out['afterRetrieval'] = _mem();
            expect(correct, _queries.length, reason: '$top');
          } finally {
            await retriever.dispose();
          }
        } finally {
          await embedder.dispose();
        }
        out['end'] = _mem();
        out['result'] = 'pass';
      } catch (e) {
        out['result'] = 'fail';
        out['error'] = '$e';
        rethrow;
      } finally {
        report();
      }
    });
  }, timeout: const Timeout(Duration(minutes: 40)));
}
