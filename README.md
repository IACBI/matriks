<a id="top"></a>
# Matriks

Interactive linear algebra with exact matrix arithmetic and guided visual solutions.

![Flutter 3.50.4](https://img.shields.io/badge/Flutter-3.50.4-02569B?logo=flutter&logoColor=white)
![Dart 3.14.4](https://img.shields.io/badge/Dart-3.14.4-0175C2?logo=dart&logoColor=white)
![Platforms](https://img.shields.io/badge/platforms-web%20%7C%20windows%20%7C%20android%20%7C%20ios%20%7C%20linux%20%7C%20macos-555)
![Tests](https://img.shields.io/badge/tests-app%20%2B%20engine-success)
![License](https://img.shields.io/badge/license-Apache--2.0-blue)

**Read this in:** [English](#english) · [Türkçe](#turkce)

---
<a id="english"></a>
## English

### Overview

**Try it in the browser:** <https://iacbi.github.io/matriks/> — the full app, nothing to install.

Matriks teaches linear algebra by showing the work. Twelve topics — from Gauss-Jordan elimination to eigenvectors — are solved with exact `BigInt` rational arithmetic, so a fraction stays a fraction and never drifts into floating-point noise. Each solution is replayed step by step: the operands that feed a cell are highlighted while the cell changes, and the arithmetic behind it stays on screen afterwards.

Results are labelled honestly. Every solution states its accuracy and completeness; no value is ever rounded, and a size an operation does not support is reported as unsupported rather than answered.

Everything runs on the device. There is no backend, account system or remote data store; only preferences, the last topic opened and the list of finished topics are stored, never matrices or quiz answers.

Know the numerical boundaries before relying on it. Most operations accept dimensions 1–5. Eigen analysis covers 2×2 and 3×3 only, and nothing in it is rounded: irrational and complex eigenvalues are written exactly in radicals (Cardano's formula or cosines for an irreducible cubic), every eigenvalue gets exact eigenvectors, and a repeated eigenvalue gets its whole eigenspace. It is not a general-purpose numerical eigensolver. Cell input is capped at 32 characters to bound user-controlled computation.

### Features

- **Twelve topics on a suggested learning path** — entry-wise operations, elimination (RREF, REF, `Ax = b`), matrix algebra (determinant, inverse), decomposition and spectra (rank-nullity, LU, eigenvalues), and visual practice (2D transformations, quiz) — numbered in that order, with a small drawing of each operation and a "Continue where you left off" card.
- **Exact arithmetic** throughout. Rationals are stored as `BigInt` numerator and denominator; results are shown as fractions, or on demand as exact decimals with the repeating part marked. The result screen and a finished lesson each recompute the answer with an independent method (for example A·A⁻¹ = I, or Av = λv for an exact eigenpair) when the operation has one to offer.
- **Guided playback** driven by the visible animation rather than a background timer: pause, step forward and back, scrub inside an operation, replay, and scale speed from 0.25× to 4×. Every lesson is a single stage — matrix, role legend, a one-sentence phase caption and a collapsible details drawer — at any screen width.
- **Readable work.** Long exact expressions shrink to a 14 px floor and then scroll instead of truncating; the full calculation for any cell is one tap away.
- **Practice** with a curated five-question round plus generated rounds from random small matrices, where every wrong option names the misconception it comes from.
- **Five languages** (English, Turkish, Simplified Chinese, Spanish, Russian), light, dark and chalkboard themes, adaptive layout from 320 px upwards, system text scaling and reduced-motion support.

### Requirements

A Flutter SDK satisfying the Dart constraint `^3.14.0` in `pubspec.yaml`. Validated against Flutter 3.50.4 / Dart 3.14.4.

### Installation

The engine is a separate package, so resolve both:

```sh
flutter pub get
cd packages/matrix_engine
dart pub get
cd ../..
flutter gen-l10n
```

### Usage

```sh
flutter run
```

Release builds:

```sh
flutter build web --release --no-web-resources-cdn
flutter build windows --release
```

Serve `build/web` through any HTTP server. `--no-web-resources-cdn` bundles CanvasKit with the app instead of loading it from Google's CDN, so the offline worker can cache it and the app keeps working offline after one visit. When distributing the Windows build, ship the whole `build/windows/x64/runner/Release` directory — the executable needs its DLLs and `data` folder.

CI builds the web app and all five native apps for every pull request. Web and Windows have been checked by hand and Android on an emulator; the iOS and macOS apps are only compiled, unsigned, and have never been run. An Android release build is signed with the debug key unless the owner's `android/key.properties` names the upload key, and the Windows executable is unsigned. [PUBLISHING.md](docs/PUBLISHING.md) covers store releases.

### Configuration

Language, theme, solution mode, default playback speed, explanation level, number view and player keyboard shortcuts live in the in-app Settings tab and persist locally through versioned preferences, along with the last topic opened and which topics were finished — never matrices or quiz answers.

Translations are edited in all five `lib/l10n/app_*.arb` source files and regenerated with `flutter gen-l10n`. Never edit `lib/l10n/generated/` by hand.

### Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) is the short version; [AGENTS.md](AGENTS.md) is the working contract: architecture boundaries, playback invariants, UI and accessibility rules, and the commands expected before delivery. Read it before changing the step player or the engine. Security reports go through [SECURITY.md](SECURITY.md), not a public issue.

```sh
flutter analyze
flutter test
cd packages/matrix_engine && dart analyze && dart test
```

An optional animation benchmark is excluded from the default suite:

```sh
flutter test tool/motion_benchmark_test.dart --reporter expanded
```

Start from the [documentation index](docs/README.md). [DECISIONS.md](docs/DECISIONS.md) explains the reasons and accepted limits; [ROADMAP.md](docs/ROADMAP.md) lists proposed work, which is not implemented behaviour. Keep disposable logs and screenshots in the ignored `output/` directory.

### License

Apache License 2.0 — see [LICENSE](LICENSE). It grants use, modification and
redistribution, requires modified files to be marked, and includes an express
patent grant from every contributor.

Maintained by 𝓐.𝓒.𝓑.

[⬆ Back to top](#top)

---
<a id="turkce"></a>
## Türkçe

### Genel Bakış

**Tarayıcıda deneyin:** <https://iacbi.github.io/matriks/> — uygulamanın tamamı, kurulum gerekmez.

Matriks lineer cebiri işlemi göstererek öğretir. Gauss-Jordan eliminasyonundan özvektörlere kadar on iki konu, tam `BigInt` rasyonel aritmetiğiyle çözülür; kesir kesir kalır, kayan nokta gürültüsüne dönüşmez. Her çözüm adım adım oynatılır: bir hücreyi besleyen operandlar hücre değişirken vurgulanır, arkasındaki aritmetik sonrasında da ekranda durur.

Sonuçlar dürüstçe etiketlenir. Her çözüm doğruluğunu ve kapsamını belirtir; hiçbir değer yuvarlanmaz, bir işlemin desteklemediği boyut da yanıtlanmak yerine desteklenmiyor olarak bildirilir.

Her şey cihazda çalışır. Arka uç, hesap sistemi veya uzak veri deposu yoktur; yalnızca tercihler, son açılan konu ve tamamlanan konuların listesi saklanır; matrisler ve test cevapları saklanmaz.

Güvenmeden önce sayısal sınırları bilin. İşlemlerin çoğu 1–5 boyutlarını kabul eder. Özdeğer analizi yalnızca 2×2 ve 3×3 matrisleri kapsar ve hiçbir değeri yuvarlamaz: irrasyonel ve karmaşık özdeğerler köklü ifadelerle kesin yazılır (indirgenemez kübikte Cardano formülü ya da kosinüslerle), her özdeğerin kesin özvektörleri verilir, tekrarlı bir özdeğer için özuzayın tamamı bulunur. Genel amaçlı bir sayısal özdeğer çözücüsü değildir. Kullanıcı kaynaklı hesaplamayı sınırlamak için hücre girdisi 32 karakterle sınırlıdır.

### Özellikler

- **Önerilen bir öğrenme yolunda on iki konu** — terim bazlı işlemler, eliminasyon (RREF, REF, `Ax = b`), matris cebiri (determinant, ters), ayrışım ve spektral teori (rank-sıfırlık, LU, özdeğerler) ve görsel alıştırma (2B dönüşümler, test) — bu sırayla numaralandırılır, her biri işlemi anlatan küçük bir çizimle gösterilir ve "Kaldığın yerden devam et" kartı sunulur.
- **Baştan sona tam aritmetik.** Rasyonel sayılar `BigInt` pay ve payda olarak tutulur; sonuçlar kesir olarak, istenirse devreden kısmı işaretlenmiş tam ondalık olarak gösterilir. Sonuç ekranı ve tamamlanan her ders, işlemin bağımsız bir doğrulaması varsa sonucu farklı bir yöntemle yeniden hesaplar (örneğin A·A⁻¹ = I ya da kesin bir özdeğer çifti için Av = λv).
- **Rehberli oynatma**, arka planda çalışan bir sayaçla değil görünen animasyonla ilerler: duraklatma, ileri/geri adım, işlem içinde gezinme, tekrar oynatma ve 0,25×–4× arası hız. Her ders, ekran genişliği ne olursa olsun tek bir sahnede gösterilir: matris, rol lejantı, tek cümlelik bir aşama açıklaması ve katlanabilir bir ayrıntı çekmecesi.
- **Okunabilir işlem.** Uzun tam ifadeler 14 px tabanına kadar küçülür, sonra kırpılmak yerine kaydırılır; herhangi bir hücrenin tam hesabı tek dokunuş uzaklıktadır.
- **Alıştırma**, elle hazırlanmış beş soruluk bir turla başlar, ardından rastgele küçük matrislerden yeni turlar üretir; her yanlış seçenek hangi yanılgıdan geldiğini söyler.
- **Beş dil** (İngilizce, Türkçe, Basitleştirilmiş Çince, İspanyolca, Rusça), açık, koyu ve kara tahta temaları, 320 px'ten itibaren uyarlanan yerleşim, sistem yazı ölçeği ve azaltılmış hareket desteği.

### Gereksinimler

`pubspec.yaml` içindeki `^3.14.0` Dart kısıtını karşılayan bir Flutter SDK. Flutter 3.50.4 / Dart 3.14.4 ile doğrulandı.

### Kurulum

Motor ayrı bir paket olduğu için ikisini de çözün:

```sh
flutter pub get
cd packages/matrix_engine
dart pub get
cd ../..
flutter gen-l10n
```

### Kullanım

```sh
flutter run
```

Yayın derlemeleri:

```sh
flutter build web --release --no-web-resources-cdn
flutter build windows --release
```

`build/web` dizinini herhangi bir HTTP sunucusuyla yayınlayın. `--no-web-resources-cdn` CanvasKit'i Google'ın CDN'inden yüklemek yerine uygulamayla birlikte paketler; böylece offline worker onu önbelleğe alabilir ve uygulama bir ziyaretten sonra çevrimdışı da açılır. Windows derlemesini dağıtırken `build/windows/x64/runner/Release` dizininin tamamını gönderin — çalıştırılabilir dosya kendi DLL'lerine ve `data` klasörüne ihtiyaç duyar.

CI her pull request için web uygulamasını ve beş yerel uygulamanın hepsini derler. Web ve Windows elle, Android emülatörde denendi; iOS ve macOS yalnızca imzasız olarak derleniyor, hiç çalıştırılmadı. Android yayın derlemesi, proje sahibinin `android/key.properties` dosyası upload anahtarını göstermedikçe debug anahtarıyla imzalanır; Windows çalıştırılabilir dosyası imzasızdır. Mağaza yayını için [PUBLISHING.md](docs/PUBLISHING.md) dosyasına bakın.

### Yapılandırma

Dil, tema, çözüm modu, varsayılan oynatma hızı, açıklama düzeyi, sayı görünümü ve oynatıcı klavye kısayolları uygulama içindeki Ayarlar sekmesinde yer alır; son açılan konu ve tamamlanan konularla birlikte sürümlenmiş tercihler aracılığıyla yerelde saklanır — matrisler ve test cevapları hiçbir zaman saklanmaz.

Çeviriler beş `lib/l10n/app_*.arb` kaynak dosyasının tamamında düzenlenir ve `flutter gen-l10n` ile yeniden üretilir. `lib/l10n/generated/` dizinini elle düzenlemeyin.

### Katkı

[CONTRIBUTING.md](CONTRIBUTING.md) kısa özettir; [AGENTS.md](AGENTS.md) çalışma sözleşmesidir: mimari sınırlar, oynatma değişmezleri, arayüz ve erişilebilirlik kuralları, teslimden önce beklenen komutlar. Step player'a veya motora dokunmadan önce okuyun. Güvenlik bildirimleri açık bir issue yerine [SECURITY.md](SECURITY.md) üzerinden iletilir.

```sh
flutter analyze
flutter test
cd packages/matrix_engine && dart analyze && dart test
```

Varsayılan paketin dışında tutulan isteğe bağlı bir animasyon benchmark'ı var:

```sh
flutter test tool/motion_benchmark_test.dart --reporter expanded
```

[Dokümantasyon dizininden](docs/README.md) başlayın. [DECISIONS.md](docs/DECISIONS.md) gerekçeleri ve kabul edilen sınırları anlatır; [ROADMAP.md](docs/ROADMAP.md) önerilen işleri listeler, bunlar uygulanmış davranış değildir. Atılabilir log ve ekran görüntülerini yoksayılan `output/` dizininde tutun.

### Lisans

Apache License 2.0 — bkz. [LICENSE](LICENSE). Kullanma, değiştirme ve yeniden
dağıtma hakkı verir, değiştirilen dosyaların işaretlenmesini şart koşar ve her
katkıcının açıkça verdiği bir patent lisansını içerir.

𝓐.𝓒.𝓑 tarafından sürdürülmektedir.

[⬆ Başa Dön](#top)
