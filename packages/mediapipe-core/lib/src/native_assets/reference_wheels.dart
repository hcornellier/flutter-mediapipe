/// Google's official Python wheel the tests treat as ground truth on a host.
///
/// The reference tools run Google's own Python API from this wheel, and the
/// tests compare the family libraries with what it answered. Each receipt
/// records the wheel's and its C library's digests, which the tests check
/// against these pins. It is Google's `mediapipe-nightly` 1.1.0 release
/// candidate, a release older than the family libraries
/// (`familyRuntimeVersion`, Google's 1.3.1 nightly of December 9). Google
/// published 1.1.0 itself on October 6, 2026 and a 1.1.1 nightly on
/// October 13; the pins move with the next regeneration of every fixture.
/// The family libraries' CPU output matches this wheel exactly on macOS, and
/// since 1.3.0 their Metal output is within measured bounds of its Metal
/// output (`mediapipe_vision`'s `test/fixtures/macos_metal`).
typedef ReferenceWheel = ({
  String version,
  String url,
  String wheelSha256,
  String libraryName,
  String librarySha256,
});

/// Google's wheel for each host that generates references.
const referenceWheels = <String, ReferenceWheel>{
  'macos/arm64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/22/e7/'
        '4ab757489c2a167e7e84ff627389e7476c12e4b4998a332a7189d8b98eb0/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-macosx_11_0_arm64.whl',
    wheelSha256:
        '357a587c9ecfe73150a955cefd3715d01c1b5b58d70f9b09b1a80cb7f8761b2c',
    libraryName: 'libmediapipe.dylib',
    librarySha256:
        'a9d0e783f1aef73aae4a0e2df46154ced7d3dcb9ccd36989c092592921afcad6',
  ),
  'linux/x64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/eb/ec/'
        '2caa83a45c295839e03a3dcbc3f2c883d5e07e128b1975a109420420b829/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-manylinux_2_28_x86_64.whl',
    wheelSha256:
        '634184cef1c39beb1bf0d0997a20e564c952303afc4cb42d18f2050a549393a2',
    libraryName: 'libmediapipe.so',
    librarySha256:
        '273e2ea1757c0e88e580c64829160f7711fdcd89ac2673a8fbbcab3058926087',
  ),
  'linux/arm64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/70/5c/'
        '3967ed9ee966cd212bb6c02a4354ef91508131e728639457e65be7aa1b1b/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-manylinux_2_28_aarch64.whl',
    wheelSha256:
        '95e0df7c6fde228a8cc63cd2eccaf5adbdb0b6549807c5f23c0026908b7516f8',
    libraryName: 'libmediapipe.so',
    librarySha256:
        '6df1b1ed2a0e6f28c386ff4d9117d5d33c4b1ab8afe4e44513dd889f91ece065',
  ),
  'windows/x64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/e4/e9/'
        '1fb04b4463213710ed62f1be71b22670d82a2d46316126cc6e8fb9b841c5/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-win_amd64.whl',
    wheelSha256:
        'b3ce6b3b4a3e870195930cbd96f626f49ad192ab591df0d9846a24302f64c0ff',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        '67671f2f1bb5bf5ffcf6c1e7567859247f8fac7f111878b7b9b7e30f4bd8e103',
  ),
  'windows/arm64': (
    version: '1.1.0rc20260925',
    url:
        'https://files.pythonhosted.org/packages/40/b4/'
        '1eca9cdad46b493d93365f751c3cb4024df4bf38e9fd405ac398e2cd7d05/'
        'mediapipe_nightly-1.1.0rc20260925-py3-none-win_arm64.whl',
    wheelSha256:
        '63826a3b70c74e2e496d7ee2218c92c78bd461655daabc459bf599aaf03f1230',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        '0f1ad9e15b82b836e363d8748a1ea6fc8ed29566556a27789ed454eef295487d',
  ),
};

/// Google's wheel for the tasks whose 1.2 answers [referenceWheels]' 1.1.0
/// cannot give: the Audio Transcriber and Text to Speech, new in Google's
/// 1.2.2 C API, the classic text tasks, whose Language Detector drops
/// low-probability languages since 1.1.0, and the Interactive Segmenter,
/// whose masks changed in 1.2.3. It is Google's `mediapipe` 1.2.3 release,
/// the release of November 11 that the family libraries also come from.
const releaseReferenceWheels = <String, ReferenceWheel>{
  'macos/arm64': (
    version: '1.3.1rc20261209',
    url:
        'https://files.pythonhosted.org/packages/42/b4/'
        'da1a9608c9759e5bc700a4fc5fb812648b6c2a7df2e50224601155c9c328/'
        'mediapipe_nightly-1.3.1rc20261209-py3-none-macosx_11_0_arm64.whl',
    wheelSha256:
        '372c8f210f0f58e5acce0b5b6b477a04cb0a2762981c22916c15f9710f93c8de',
    libraryName: 'libmediapipe.dylib',
    librarySha256:
        '7373faeffd4c01f6b7b829c1d4d1ea56db0b85ef410b80a7cdeedaf4dd4d59f5',
  ),
  'linux/x64': (
    version: '1.3.1rc20261209',
    url:
        'https://files.pythonhosted.org/packages/a7/70/'
        'f047710c08408af37fbfb54b8be1e1fac7295ece86f61d628ee6a96c850b/'
        'mediapipe_nightly-1.3.1rc20261209-py3-none-manylinux_2_28_x86_64.whl',
    wheelSha256:
        'ee19639a58af5110821bb482ad8ad3ecdc2ae3e9f42f0b6012e18f6fb618cee0',
    libraryName: 'libmediapipe.so',
    librarySha256:
        'b7746b7dbfb397b2aef5530f3d9d33ebb936b3496c52bf72bf18daad84694298',
  ),
  'linux/arm64': (
    version: '1.3.1rc20261209',
    url:
        'https://files.pythonhosted.org/packages/b8/94/'
        '82c063a29d5a8e91a7d1622f454f1103b30563359fe989a2abff96313856/'
        'mediapipe_nightly-1.3.1rc20261209-py3-none-manylinux_2_28_aarch64.whl',
    wheelSha256:
        '2030d9075a174b3817272315ffe4c91ec08294959ac942dccf8d8f9de00e96fb',
    libraryName: 'libmediapipe.so',
    librarySha256:
        '44296ffc286de37c474c0861239fbf0a2b6148bc9794a52c0ba5dfe3ab55fd17',
  ),
  'windows/x64': (
    version: '1.3.1rc20261209',
    url:
        'https://files.pythonhosted.org/packages/56/a2/'
        '095571ba410ff256eeef945235ddbab0fda279c21857075e172145d943ff/'
        'mediapipe_nightly-1.3.1rc20261209-py3-none-win_amd64.whl',
    wheelSha256:
        'bdcb8164dbedc04b4a785b3cf98106aa340fc58170660da6aa1d5802283a98c4',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        '45f9b04d6824d07a6d371eaf2356d18dedcfc12dba605b8744943ea5394015fa',
  ),
  'windows/arm64': (
    version: '1.3.1rc20261209',
    url:
        'https://files.pythonhosted.org/packages/6d/11/'
        '5b9cec217454075a68ec8f3c8a15dd94327510ef3281e47518ed6eee64a2/'
        'mediapipe_nightly-1.3.1rc20261209-py3-none-win_arm64.whl',
    wheelSha256:
        '579b25e59f9c85576e6fc58f4c9ac19e6a639f31c0db23bb39b5a9e9d69809e8',
    libraryName: 'libmediapipe.dll',
    librarySha256:
        'a937a24db6b7b1135e2d84c1877cdc628b1f4b23665a37c7b33f39ba05bac742',
  ),
};

/// The [referenceWheels] row for [target] (such as `macos/arm64`), or null
/// where no host generates references.
ReferenceWheel? referenceWheel(String target) => referenceWheels[target];

/// The [releaseReferenceWheels] row for [target], or null where no host
/// generates references with it.
ReferenceWheel? releaseReferenceWheel(String target) =>
    releaseReferenceWheels[target];
