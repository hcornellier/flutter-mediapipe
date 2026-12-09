import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';
import 'package:yaml/yaml.dart';

import '../../native_assets.dart';

/// The name each task family binds its own MediaPipe library under:
/// `package:mediapipe_vision/mediapipe.dylib`, `package:mediapipe_text/...`
/// and `package:mediapipe_audio/...`.
///
/// Google builds one C library per family, so an app bundles only the
/// families it depends on. The libraries keep their symbols to themselves,
/// so the three load side by side in one process.
const familyRuntimeAssetName = 'mediapipe.dylib';

/// Google's MediaPipe build that names the mirror release holding the
/// libraries: the 1.3.1 nightly build of December 9, 2026.
const familyRuntimeVersion = '1.3.1-nightly.20261209';

/// Google's archive of the December 9, 2026 build, where the hooks download
/// Google's libraries: each one is read from it with HTTP range requests,
/// without the rest of the archive.
///
/// `hooks.user_defines.mediapipe_core.asset_source` replaces it for offline
/// and mirrored builds: a directory or URL holding each file under its
/// SHA-256.
const familyRuntimeArchiveUrl =
    'https://storage.googleapis.com/mediapipe-assets/prebuilts/'
    'mediapipe_tasks_c/20261209/mediapipe_tasks_c_20261209.zip';

/// One of Google's files, exactly as Google ships it.
final class FamilyRuntime {
  /// Pins the file at [path] in Google's archive by digest and size.
  const FamilyRuntime(this.path, this.sha256, this.bytes);

  /// Where the file is in [familyRuntimeArchiveUrl], such as
  /// `vision/darwin_arm64/libmediapipe_tasks_vision.dylib`.
  final String path;

  /// Google's file name: a library, or a framework zip on iOS.
  String get fileName => path.substring(path.lastIndexOf('/') + 1);

  /// SHA-256 of the only accepted bytes.
  final String sha256;

  /// Exact size in bytes.
  final int bytes;

  /// The download: the file in Google's archive. The hook saves it as
  /// [fileName].
  DownloadAsset get asset =>
      DownloadAsset(url: '$familyRuntimeArchiveUrl#$path', sha256: sha256);
}

/// Google's per-family libraries, by family and build target.
///
/// Android has 32-bit ARM too, which Flutter's release builds include, though
/// no task claims it; browsers run Google's JavaScript runtime instead.
///
/// Every file comes from Google's nightly build of December 9, 2026
/// (MediaPipe 1.3.1), unmodified. iOS has one framework zip for devices and
/// one for the Simulator.
const familyRuntimes = <String, Map<String, FamilyRuntime>>{
  'vision': {
    'macos/arm64': FamilyRuntime(
      'vision/darwin_arm64/libmediapipe_tasks_vision.dylib',
      'c95d1a92e2bd282d282323a1a60efb57b9351bf1b11c29a4f63e8844b479ddff',
      30351824,
    ),
    'android/arm64': FamilyRuntime(
      'vision/android_arm64-v8a/libmediapipe_tasks_vision.so',
      '88873822ede9966fa4d84a02b7987694da36f274e8a37ec2f9ae52f596184e41',
      18905744,
    ),
    'android/arm': FamilyRuntime(
      'vision/android_armeabi-v7a/libmediapipe_tasks_vision.so',
      '5e12c9c45f2e2ac580b3b5099accb75ba1bf7ac95b8b70f6565d738185550450',
      13581160,
    ),
    'android/x64': FamilyRuntime(
      'vision/android_x86_64/libmediapipe_tasks_vision.so',
      '9524aecaa2ced423eccd94a3a6441cd3b6f2bd34f2bdc431308460cff863f9cc',
      23265744,
    ),
    'ios/arm64': FamilyRuntime(
      'vision/ios_arm64/MediaPipeTasksVisionC.framework.zip',
      '2b6e4c326cacfbfdef4d069be7975ff790a6960127e60d421c77e7ac2b54f466',
      9329938,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'vision/ios_simulator/MediaPipeTasksVisionC.framework.zip',
      '9b90ab9954ba736a9d03842d9d9b0511cc6785cdb2857c8761e33b8e125fab28',
      20131736,
    ),
    'linux/x64': FamilyRuntime(
      'vision/linux_x86_64/libmediapipe_tasks_vision.so',
      '936f5d67e7ba97f46ceb90e492f0b504e76eebcda56ea289d0bb93008b62290e',
      41207616,
    ),
    'linux/arm64': FamilyRuntime(
      'vision/linux_arm64/libmediapipe_tasks_vision.so',
      'a84dfb7a01f46fdcef26fa56621abffabe113c77be0586717c6ea152c4a13e61',
      37102432,
    ),
    'windows/x64': FamilyRuntime(
      'vision/windows_x86_64/mediapipe_tasks_vision.dll',
      'ed70aa7828f8563ce158233e7ac02598468bd5c15080e0e831d519aa387d98ce',
      29980672,
    ),
    'windows/arm64': FamilyRuntime(
      'vision/windows_arm64/mediapipe_tasks_vision.dll',
      '65721766111ef5c7fc83dfa38998de3a40fd4da7572b429eba117e36eb3bd866',
      23097856,
    ),
  },
  'text': {
    'macos/arm64': FamilyRuntime(
      'text/darwin_arm64/libmediapipe_tasks_text.dylib',
      'd4731d99539cbcd6b49ceb4f073427e103c41a820824e7c1ae7e1b5930f662da',
      29220688,
    ),
    'android/arm64': FamilyRuntime(
      'text/android_arm64-v8a/libmediapipe_tasks_text.so',
      '1b5662d81e7164e476751a841344c6287f559fae1382cff125bdd191c2ce4629',
      18269520,
    ),
    'android/arm': FamilyRuntime(
      'text/android_armeabi-v7a/libmediapipe_tasks_text.so',
      '0e6aa405832f816724435a1aba31f7d808d8edf377dad81b7aebab69356a6e14',
      12785960,
    ),
    'android/x64': FamilyRuntime(
      'text/android_x86_64/libmediapipe_tasks_text.so',
      '7880431112b203381a88c0acad71bc4d90f6704be9f6f2106d64a38cbcdf6715',
      22281296,
    ),
    'ios/arm64': FamilyRuntime(
      'text/ios_arm64/MediaPipeTasksTextC.framework.zip',
      '4315ae3a8367ff7a99299d590835730a8560d4288065dd350e1eeafff9051e88',
      9290370,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'text/ios_simulator/MediaPipeTasksTextC.framework.zip',
      '3680f8e41ba94303aa557a79400051714be1bec5044dc2d4f9275e7a45015351',
      19377843,
    ),
    'linux/x64': FamilyRuntime(
      'text/linux_x86_64/libmediapipe_tasks_text.so',
      'f3797b37fe517ee86eebac3e7aef2bcaea23eabbadc92de6f735c0f993eb252c',
      43304560,
    ),
    'linux/arm64': FamilyRuntime(
      'text/linux_arm64/libmediapipe_tasks_text.so',
      'd88e53dccd088f15fb37312a41a1b55d44521c59b385539f76888faf72141955',
      39523384,
    ),
    'windows/x64': FamilyRuntime(
      'text/windows_x86_64/mediapipe_tasks_text.dll',
      '09e02bd45a7ec845825d0e778a49b5a1437334f3fa47b5a2ec01a484d505dc50',
      31497728,
    ),
    'windows/arm64': FamilyRuntime(
      'text/windows_arm64/mediapipe_tasks_text.dll',
      '330a64720d68492046de08d4659476f0b2749edf0b14b5e5ecc1da4fd94e8c03',
      25068544,
    ),
  },
  'audio': {
    'macos/arm64': FamilyRuntime(
      'audio/darwin_arm64/libmediapipe_tasks_audio.dylib',
      'a7f063392fcb4b71cff84a10fdb014564e73e91667d32d17f83659e001404cb9',
      26970016,
    ),
    'android/arm64': FamilyRuntime(
      'audio/android_arm64-v8a/libmediapipe_tasks_audio.so',
      'd251884f2e3018f8e338273d8e2230513dfac3e75eb9f1c15846306a7eb0a56d',
      17329424,
    ),
    'android/arm': FamilyRuntime(
      'audio/android_armeabi-v7a/libmediapipe_tasks_audio.so',
      '60d35aa381be6e838bdea232179014e841d50b4595733a92ee45ff3944549d0d',
      12240040,
    ),
    'android/x64': FamilyRuntime(
      'audio/android_x86_64/libmediapipe_tasks_audio.so',
      '551576f886d06f812520553dfd0f0d377a4f9e4fde2ead838e8bf25f27789531',
      21317072,
    ),
    'ios/arm64': FamilyRuntime(
      'audio/ios_arm64/MediaPipeTasksAudioC.framework.zip',
      '7c7421b6b3d1a267a0f613b8ce0573e15b6935e9c93079cc5e22901dd7f21450',
      9085282,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'audio/ios_simulator/MediaPipeTasksAudioC.framework.zip',
      'a339a1868b1ab06e3aa9843ef45fbafbb3e389dc7ce9e7cfcb32de5d6c7d1c94',
      19028343,
    ),
    'linux/x64': FamilyRuntime(
      'audio/linux_x86_64/libmediapipe_tasks_audio.so',
      '79b27eb7f5f1e69256ed6e237021ed67f98d8320a096011bb675e2e655dd04ab',
      43967424,
    ),
    'linux/arm64': FamilyRuntime(
      'audio/linux_arm64/libmediapipe_tasks_audio.so',
      '94dac284d0dcd0220b14937f73c9f28372f9a7cdd373bfd0725913dd30547e4e',
      40115760,
    ),
    'windows/x64': FamilyRuntime(
      'audio/windows_x86_64/mediapipe_tasks_audio.dll',
      '30bc928831feb28e8aa0260a938992fb80b6d7fe54f241391b7455e09de160df',
      52054016,
    ),
    'windows/arm64': FamilyRuntime(
      'audio/windows_arm64/mediapipe_tasks_audio.dll',
      '41861d884680c74dc697e9c38699addab4450162fdf14500080ebf11ffb0b7e1',
      41711104,
    ),
  },
  'retrieval': {
    'macos/arm64': FamilyRuntime(
      'retrieval/darwin_arm64/libmediapipe_tasks_retrieval.dylib',
      'ae237760047822fec5b641b94aa004d98d35d0a1dcb9fedfa507caf854aa4b25',
      28587264,
    ),
    'android/arm64': FamilyRuntime(
      'retrieval/android_arm64-v8a/libmediapipe_tasks_retrieval.so',
      'f4c97f56b42756159806e2f92a58100c2af5489cbe75b3915931a2cf83948451',
      17782544,
    ),
    'android/arm': FamilyRuntime(
      'retrieval/android_armeabi-v7a/libmediapipe_tasks_retrieval.so',
      '7f8cf64582fec540f7a89c4006795b42bff8412b5428e58a244ce7ff87ea5f27',
      12725672,
    ),
    'android/x64': FamilyRuntime(
      'retrieval/android_x86_64/libmediapipe_tasks_retrieval.so',
      '44a47e48110e878f52c0f6e126dc057c22c47f0aec685c00166e1a23ed720d5c',
      22016080,
    ),
    'ios/arm64': FamilyRuntime(
      'retrieval/ios_arm64/MediaPipeTasksRetrievalC.framework.zip',
      '316d24c96c2a99e4755252e72cb044ce6c1719ba4c6412ada7941317bccf8864',
      8914797,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'retrieval/ios_simulator/MediaPipeTasksRetrievalC.framework.zip',
      '523e9afdf57fba31ac4a9bcecb216056c890d6c9490d943b425e45f47d2e6d79',
      19275815,
    ),
    'linux/x64': FamilyRuntime(
      'retrieval/linux_x86_64/libmediapipe_tasks_retrieval.so',
      '6094387080a0a10e216862e83449124fc73be225973fbcfb241ac374dd33a51e',
      33713456,
    ),
    'linux/arm64': FamilyRuntime(
      'retrieval/linux_arm64/libmediapipe_tasks_retrieval.so',
      '18775135480075e042b0f3f517ff3bdae599bdfcb5ddd0e6bd243b732a2664e5',
      30301160,
    ),
    'windows/x64': FamilyRuntime(
      'retrieval/windows_x86_64/mediapipe_tasks_retrieval.dll',
      '9e914a40c5f026e6830a77f9e8bab1ba528e0bb752498918002f007ffe3634e1',
      28148736,
    ),
    'windows/arm64': FamilyRuntime(
      'retrieval/windows_arm64/mediapipe_tasks_retrieval.dll',
      '507162f2ba24fd517cfe6d070c72a6999f073c4d80768dbf122acf2d36af1beb',
      21621248,
    ),
  },
  'decision': {
    'macos/arm64': FamilyRuntime(
      'decision/darwin_arm64/libmediapipe_tasks_decision.dylib',
      '73bddb65c0a2550e1cfaf456058d77306b9684675e00ff6709f81c02f44f91fc',
      14446848,
    ),
    'android/arm64': FamilyRuntime(
      'decision/android_arm64-v8a/libmediapipe_tasks_decision.so',
      '74b562bf6424565cee571c3a24b2d78ad0666ef5613880c3f683b34d39f31943',
      13713104,
    ),
    'android/arm': FamilyRuntime(
      'decision/android_armeabi-v7a/libmediapipe_tasks_decision.so',
      '90ab006b637531dd598f64b9fbba1967704c9976130b1532de0ce4bbfbf2d3b6',
      9660392,
    ),
    'android/x64': FamilyRuntime(
      'decision/android_x86_64/libmediapipe_tasks_decision.so',
      '59b16589f480370dfc2175f79459f2a0675d61df8facf6b4c076777bf745b44f',
      17197264,
    ),
    'ios/arm64': FamilyRuntime(
      'decision/ios_arm64/MediaPipeTasksDecisionC.framework.zip',
      '2fe53ad8ca6df9f210769dccab89a14e6addbd6faa1d019b27ed6d0dcd9d59dd',
      6754223,
    ),
    'ios-simulator/arm64': FamilyRuntime(
      'decision/ios_simulator/MediaPipeTasksDecisionC.framework.zip',
      '1616878372ea638cfcb2ce9ae507eb047336bbec97ee0cb1a7183f016bf8dc8f',
      14590866,
    ),
    'linux/x64': FamilyRuntime(
      'decision/linux_x86_64/libmediapipe_tasks_decision.so',
      'd00d8a1e999913bcf53cfde0cc705e4b5f048c7863ce6e4e5cf9c9996eaf80f8',
      38471184,
    ),
    'linux/arm64': FamilyRuntime(
      'decision/linux_arm64/libmediapipe_tasks_decision.so',
      'adad281daf6428b78db5ae7e6647b9050a2c298b90618ad42c3ee8e27c744074',
      34713616,
    ),
    'windows/x64': FamilyRuntime(
      'decision/windows_x86_64/mediapipe_tasks_decision.dll',
      '9713f3d9726bcfca8887fd7945d50bc0218705f0f77ff5425c562d8f92c2c5f2',
      44409856,
    ),
    'windows/arm64': FamilyRuntime(
      'decision/windows_arm64/mediapipe_tasks_decision.dll',
      '453209f234173142b63c582879de91820f3599189efb419255f8709ae4ff3997',
      35306496,
    ),
  },
};

/// [family]'s library for [target], or an [UnsupportedError] naming the
/// targets that have one.
FamilyRuntime requireFamilyRuntime(String family, String target) {
  final runtimes = familyRuntimes[family];
  if (runtimes == null) throw ArgumentError.value(family, 'family');
  final runtime = runtimes[target];
  if (runtime != null) return runtime;
  throw UnsupportedError(_unsupportedTarget(family, target, runtimes.keys));
}

String _unsupportedTarget(
  String family,
  String target,
  Iterable<String> targets,
) => switch (target) {
  // Flutter's macOS release and profile builds include Intel unless the
  // app excludes it; debug builds target only the host.
  'macos/x64' =>
    'mediapipe_$family has no MediaPipe library for Intel Macs '
        "(macos/x64), and Flutter's macOS release and profile builds "
        'include Intel by default. Build the app for Apple Silicon only: add '
        'ARCHS = arm64 and EXCLUDED_ARCHS = x86_64 to '
        'macos/Runner/Configs/AppInfo.xcconfig, or run '
        '`flutter config --enable-macos-arm64-only`.',
  'ios-simulator/x64' =>
    'mediapipe_$family has no MediaPipe library for the Intel iOS '
        'Simulator (ios-simulator/x64). Exclude that slice in the Runner '
        "target's build settings: "
        'EXCLUDED_ARCHS[sdk=iphonesimulator*] = x86_64.',
  _ =>
    'mediapipe_$family has no MediaPipe library for $target. Targets: '
        '${targets.join(', ')}, plus browsers through Google\'s '
        'JavaScript runtime.',
};

/// The lowest Android API level Google's Android libraries load on: they are
/// built for Android 9.
const familyRuntimeMinimumAndroidApi = 28;

/// Bundles [family]'s library for the hook's target under
/// [familyRuntimeAssetName], in the calling family's package: Google's
/// per-family library ([familyRuntimes]).
Future<void> bundleFamilyRuntime(
  BuildInput input,
  BuildOutputBuilder output, {
  required String family,
}) async {
  checkFamilyRelease(input.packageName, input.packageRoot);
  final code = input.config.code;
  requireDynamicLinking(code);
  final target = buildTarget(code);
  final runtime = requireFamilyRuntime(family, target);
  if (code.targetOS == OS.android &&
      code.android.targetNdkApi < familyRuntimeMinimumAndroidApi) {
    throw UnsupportedError(
      "mediapipe_$family runs Google's MediaPipe library, which needs Android "
      '9 (API $familyRuntimeMinimumAndroidApi); this app targets API '
      '${code.android.targetNdkApi}. Set minSdk = '
      '$familyRuntimeMinimumAndroidApi in android/app/build.gradle(.kts).',
    );
  }
  final source = hookAssetSource(input);
  final cache = Directory.fromUri(
    input.outputDirectoryShared.resolve('${runtime.sha256}/'),
  );
  final download = await downloadVerified(
    runtime.asset,
    File.fromUri(cache.uri.resolve(runtime.fileName)),
    source: source,
  );
  if (await download.length() != runtime.bytes) {
    throw StateError('$target $family runtime size mismatch.');
  }
  final library = code.targetOS == OS.iOS
      ? await _extractIosBinary(
          download,
          simulator: code.iOS.targetSdk == IOSSdk.iPhoneSimulator,
        )
      : download;
  output.dependencies.add(download.uri);
  output.assets.code.add(
    CodeAsset(
      package: input.packageName,
      name: familyRuntimeAssetName,
      linkMode: DynamicLoadingBundled(),
      file: library.uri,
    ),
  );
}

/// The oldest release of each task family that reads this core's libraries:
/// 0.6.0 moved to MediaPipe 1.3.0, whose `MpBaseOptions` grew from 80 to 144
/// bytes, so every task's options after it moved by 64.
const _minimumFamilyRelease = (0, 6, 0);

/// Stops the build when [packageRoot] is a pub.dev release of [package]
/// older than [_minimumFamilyRelease], which would pass this core's
/// libraries options laid out for MediaPipe 1.2.3.
///
/// Only hosted releases are checked, where the version names the code. A path
/// or git checkout passes, as does a pubspec without a plain version.
///
/// The error names core's version from the pubspec in [coreRoot], by default
/// where `package:mediapipe_core/` resolves in the running hook.
void checkFamilyRelease(String package, Uri packageRoot, {Uri? coreRoot}) {
  final segments = packageRoot.pathSegments.where((s) => s.isNotEmpty);
  final found = _pubspecVersion(packageRoot);
  if (found == null ||
      segments.length < 3 ||
      segments.elementAt(segments.length - 3) != 'hosted' ||
      segments.last != '$package-$found') {
    return;
  }
  final release = _release(found);
  if (release == null || _compare(release, _minimumFamilyRelease) >= 0) {
    return;
  }
  final (major, minor, patch) = _minimumFamilyRelease;
  final minimum = '$major.$minor.$patch';
  final core = switch (coreRoot ?? _coreLibrary()?.resolve('../')) {
    final root? => _pubspecVersion(root),
    null => null,
  };
  throw UnsupportedError(
    '$package $found does not work with '
    '${core == null ? 'this mediapipe_core' : 'mediapipe_core $core'}, which '
    "bundles Google's MediaPipe $familyRuntimeVersion: the task options "
    'changed layout there, and $package reads the new layout from $minimum. '
    'Upgrade $package to $minimum or later (flutter pub upgrade $package).',
  );
}

/// Where `package:mediapipe_core/` resolves in the running hook, or null.
Uri? _coreLibrary() {
  try {
    return Isolate.resolvePackageUriSync(Uri.parse('package:mediapipe_core/'));
  } on Object {
    return null;
  }
}

/// The `version:` of the pubspec in [root], or null.
String? _pubspecVersion(Uri root) {
  final pubspec = File.fromUri(root.resolve('pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  try {
    final version = (loadYaml(pubspec.readAsStringSync()) as Map)['version'];
    return version is String ? version : null;
  } on Object {
    return null;
  }
}

/// [version]'s major, minor and patch, ignoring any pre-release or build
/// suffix, or null when it is not a plain version.
(int, int, int)? _release(String version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$').firstMatch(version);
  if (match == null) return null;
  return (int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
}

int _compare((int, int, int) a, (int, int, int) b) => a.$1 != b.$1
    ? a.$1.compareTo(b.$1)
    : a.$2 != b.$2
    ? a.$2.compareTo(b.$2)
    : a.$3.compareTo(b.$3);

/// The arm64 binary from Google's framework zip for an iOS device or the
/// Simulator.
///
/// It keeps Google's file name, which Flutter names the framework after.
Future<File> _extractIosBinary(File zip, {required bool simulator}) {
  final name = zip.uri.pathSegments.last.replaceFirst('.framework.zip', '');
  return _derived(zip, '${simulator ? 'simulator' : 'device'}/$name', (
    copy,
  ) async {
    final path = '$name.framework/$name';
    final entry = ZipDecoder()
        .decodeBytes(await zip.readAsBytes())
        .findFile(path);
    if (entry == null) throw StateError('${zip.path} has no $path.');
    await copy.writeAsBytes(entry.readBytes()!, flush: true);
    // The simulator binary also holds x86_64; a hook bundles one
    // architecture.
    if (simulator) {
      await _run('xcrun', [
        'lipo',
        copy.path,
        '-thin',
        'arm64',
        '-output',
        copy.path,
      ]);
    }
  });
}

/// [name] derived from the verified [source] by [prepare], made once and
/// reused only while its bytes match the digest recorded when it was made.
Future<File> _derived(
  File source,
  String name,
  Future<void> Function(File copy) prepare,
) async {
  final file = File.fromUri(source.parent.uri.resolve(name));
  final record = File('${file.path}.sha256');
  if (await file.exists() && await record.exists()) {
    if (await _digest(file) == (await record.readAsString()).trim()) {
      return file;
    }
  }
  await file.parent.create(recursive: true);
  final temporary = await file.parent.createTemp('.prepare-');
  try {
    final copy = File.fromUri(
      temporary.uri.resolve(file.uri.pathSegments.last),
    );
    await source.copy(copy.path);
    await prepare(copy);
    await record.writeAsString(await _digest(copy));
    return await copy.rename(file.path);
  } finally {
    await temporary.delete(recursive: true);
  }
}

Future<String> _digest(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

Future<String> _run(String executable, List<String> arguments) async {
  final result = await Process.run(executable, arguments);
  if (result.exitCode != 0) {
    throw StateError(
      '$executable ${arguments.join(' ')} failed (${result.exitCode}):\n'
      '${result.stderr}',
    );
  }
  return result.stdout as String;
}
