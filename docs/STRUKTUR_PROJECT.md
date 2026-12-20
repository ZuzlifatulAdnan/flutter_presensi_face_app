# Blueprint Struktur Project Flutter

Dokumen ini merangkum struktur folder dan pola arsitektur yang dipakai
`flutter_absensi_app`, supaya bisa dijadikan cetakan (template) saat memulai
aplikasi Flutter baru.

Arsitektur: **Clean-ish Architecture 3 lapis + BLoC**

```
UI (Page/Widget) → BLoC (Event/State) → Datasource → ApiClient → REST API
                                             ↓
                                        Model (fromMap/toMap)
```

---

## 1. Peta Folder Tingkat Atas

```
project_baru/
├── android/                 # native Android
├── ios/                     # native iOS
├── web/                     # target web (opsional)
├── assets/                  # gambar, ikon, font, model ML
│   ├── images/
│   ├── icons/
│   │   ├── menu/
│   │   └── nav/
│   └── icon/                # app_icon.png untuk launcher
├── docs/                    # dokumentasi internal (rilis, API, catatan)
├── test/
├── lib/                     # ← semua kode aplikasi
├── analysis_options.yaml
└── pubspec.yaml
```

---

## 2. Struktur `lib/`

Tiga folder utama saja: **core**, **data**, **presentation**.

```
lib/
├── main.dart                # entry point + registrasi semua BlocProvider
│
├── core/                    # dipakai lintas fitur (tanpa logika bisnis fitur)
│   ├── core.dart            # barrel export → cukup import core/core.dart
│   ├── assets/
│   │   ├── assets.dart      # konstanta path aset manual
│   │   └── assets.gen.dart  # hasil generate flutter_gen
│   ├── components/          # widget reusable global
│   │   ├── components.dart  # barrel export
│   │   ├── buttons.dart
│   │   ├── custom_text_field.dart
│   │   ├── custom_date_picker.dart
│   │   ├── image_picker_widget.dart
│   │   ├── search_input.dart
│   │   ├── spaces.dart      # SpaceHeight / SpaceWidth
│   │   └── dialogs/         # dialog global
│   ├── config/
│   │   └── app_config.dart  # setting runtime dari server (nama, logo, warna)
│   ├── constants/
│   │   ├── constants.dart   # barrel export
│   │   ├── colors.dart      # palet warna aplikasi
│   │   └── variables.dart   # baseUrl & konstanta lingkungan
│   ├── extensions/
│   │   ├── extensions.dart  # barrel export
│   │   ├── build_context_ext.dart   # context.push(), context.deviceWidth, …
│   │   ├── date_time_ext.dart
│   │   └── int_ext.dart             # 15000.currencyFormatRp
│   ├── helper/              # utilitas berlogika (bukan widget)
│   │   ├── device_info_helper.dart
│   │   ├── location_helper.dart
│   │   ├── radius_calculate.dart
│   │   ├── top_snackbar_widget.dart
│   │   └── xxx_notification_service.dart
│   ├── ml/                  # modul khusus (contoh: face recognition)
│   │   ├── face_engine.dart              # abstraksi
│   │   ├── face_engine_native.dart       # implementasi mobile
│   │   ├── face_engine_unsupported.dart  # fallback web
│   │   └── face_engine_provider.dart     # conditional import
│   ├── network/
│   │   ├── api_client.dart      # singleton HTTP: get/post/multipart + token
│   │   └── api_exception.dart   # error terstruktur dari server
│   └── theme/
│       └── app_theme.dart       # ThemeData terpusat
│
├── data/                    # jembatan ke sumber data
│   ├── datasources/         # satu file per domain API
│   │   ├── auth_remote_datasource.dart
│   │   ├── auth_local_datasource.dart      # SharedPreferences (token, user)
│   │   ├── user_remote_datasource.dart
│   │   └── <fitur>_remote_datasource.dart
│   └── models/
│       ├── request/         # payload yang dikirim ke server
│       │   └── xxx_request_model.dart
│       └── response/        # bentuk data dari server
│           └── xxx_response_model.dart
│
└── presentation/            # UI, dikelompokkan PER FITUR
    ├── app/                 # kerangka aplikasi (gate, logo, shell)
    │   ├── pages/
    │   └── widgets/
    ├── auth/
    │   ├── bloc/
    │   │   ├── login/
    │   │   │   ├── login_bloc.dart
    │   │   │   ├── login_bloc.freezed.dart   # generated
    │   │   │   ├── login_event.dart
    │   │   │   └── login_state.dart
    │   │   └── logout/
    │   └── pages/
    │       ├── login_page.dart
    │       └── splash_page.dart
    ├── home/
    │   ├── bloc/            # satu subfolder per use case
    │   ├── models/          # model khusus UI (enum status, view model)
    │   ├── pages/
    │   │   └── <sub_flow>/  # halaman bertingkat dikelompokkan lagi
    │   └── widgets/         # widget khusus fitur ini
    ├── history/
    ├── profile/
    └── <fitur_lain>/
```

### Aturan penempatan file

| Pertanyaan | Taruh di |
|---|---|
| Widget dipakai ≥2 fitur? | `core/components/` |
| Widget hanya 1 fitur? | `presentation/<fitur>/widgets/` |
| Fungsi murni / util? | `core/helper/` atau `core/extensions/` |
| Panggil endpoint API? | `data/datasources/` |
| Bentuk JSON dari/ke server? | `data/models/response/` atau `request/` |
| State layar? | `presentation/<fitur>/bloc/<use_case>/` |

---

## 3. Pola BLoC (1 use case = 1 folder)

Setiap aksi (login, ambil daftar, simpan, hapus) punya folder sendiri berisi
**3 file + 1 generated**. Pakai `freezed` supaya event/state ringkas.

**`login_bloc.dart`**

```dart
import 'package:bloc/bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'login_bloc.freezed.dart';
part 'login_event.dart';
part 'login_state.dart';

class LoginBloc extends Bloc<LoginEvent, LoginState> {
  final AuthRemoteDatasource _datasource;

  LoginBloc(this._datasource) : super(const _Initial()) {
    on<_Login>((event, emit) async {
      emit(const _Loading());
      final result = await _datasource.login(event.email, event.password);
      result.fold(
        (l) => emit(_Error(l)),
        (r) => emit(_Success(r)),
      );
    });
  }
}
```

**`login_event.dart`**

```dart
part of 'login_bloc.dart';

@freezed
class LoginEvent with _$LoginEvent {
  const factory LoginEvent.started() = _Started;
  const factory LoginEvent.login(String email, String password) = _Login;
}
```

**`login_state.dart`**

```dart
part of 'login_bloc.dart';

@freezed
class LoginState with _$LoginState {
  const factory LoginState.initial() = _Initial;
  const factory LoginState.loading() = _Loading;
  const factory LoginState.success(AuthResponseModel data) = _Success;
  const factory LoginState.error(String error) = _Error;
}
```

Generate file `.freezed.dart`:

```bash
dart run build_runner build --delete-conflicting-outputs
```

---

## 4. Pola Datasource

Selalu kembalikan `Either<String, T>` (dartz) — kiri = pesan error siap tampil,
kanan = data. Dengan begitu BLoC tidak pernah perlu `try/catch`.

```dart
class AuthRemoteDatasource {
  final ApiClient _api = ApiClient.instance;

  /// `POST /api/login`
  Future<Either<String, AuthResponseModel>> login(
    String email,
    String password,
  ) async {
    try {
      final res = await _api.post(
        '/api/login',
        auth: false,                 // endpoint publik, tanpa Bearer token
        body: {'email': email, 'password': password},
      );
      return Right(AuthResponseModel.fromMap(res.raw));
    } on ApiException catch (e) {
      return Left(e.message);        // error HTTP terstruktur dari server
    } catch (e) {
      return const Left('Gagal memproses data dari server. Coba lagi.');
    }
  }
}
```

`ApiClient` (singleton di `core/network/`) bertanggung jawab atas:

- base URL diambil dari `core/constants/variables.dart`
- menyisipkan header `Authorization: Bearer <token>` otomatis
- membungkus respons `{success, message, data, meta}` menjadi `ApiEnvelope`
- upload `multipart/form-data` berbasis **bytes** (bukan path) agar jalan di web
- callback `onUnauthenticated` saat server membalas 401

---

## 5. Pola `main.dart`

```dart
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  await AppConfig.loadCached();                 // setting tersimpan (offline-first)
  ApiClient.onUnauthenticated = _handleSessionExpired;
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => LoginBloc(AuthRemoteDatasource())),
        BlocProvider(create: (_) => GetUserBloc(UserRemoteDatasource())),
        // … satu baris per bloc global
      ],
      child: MaterialApp(
        navigatorKey: appNavigatorKey,          // untuk force-logout saat 401
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const SplashPage(),
      ),
    );
  }
}
```

BLoC yang hanya dipakai satu layar boleh di-provide lokal di halaman tersebut,
tidak harus didaftarkan global.

---

## 6. Dependensi Inti (`pubspec.yaml`)

Set minimum untuk mereplikasi pola ini:

```yaml
dependencies:
  flutter:
    sdk: flutter

  # State management & functional
  flutter_bloc: ^9.1.0
  bloc: ^9.0.1
  freezed_annotation: ^3.0.0
  dartz: ^0.10.1

  # Jaringan
  http: ^1.6.0
  http_parser: ^4.1.2

  # Penyimpanan lokal
  shared_preferences: ^2.5.5
  path_provider: ^2.1.5

  # UI
  google_fonts: ^8.1.0
  flutter_svg: ^2.3.0
  intl: ^0.20.2

dev_dependencies:
  flutter_test:
    sdk: flutter
  build_runner: ^2.15.1
  freezed: ^3.2.5
  flutter_gen_runner: ^5.15.0
  flutter_lints: ^6.0.0
  flutter_launcher_icons: ^0.14.4

flutter_gen:
  output: lib/core/assets/
  integrations:
    flutter_svg: true
```

Tambahan sesuai kebutuhan aplikasi:

| Kebutuhan | Paket |
|---|---|
| Lokasi & peta | `geolocator`, `flutter_map`, `latlong2` |
| Kamera & wajah | `camera`, `google_mlkit_face_detection`, `tflite_flutter`, `image` |
| Scan QR | `mobile_scanner` |
| Notifikasi lokal | `flutter_local_notifications`, `timezone` |
| Berkas & gambar | `image_picker`, `file_picker`, `flutter_image_compress` |
| Info perangkat/app | `device_info_plus`, `package_info_plus` |

---

## 7. Perintah Bootstrap Project Baru

```bash
flutter create --org com.perusahaan nama_app_baru
cd nama_app_baru

# Kerangka folder
mkdir -p lib/core/{assets,components/dialogs,config,constants,extensions,helper,network,theme}
mkdir -p lib/data/{datasources,models/request,models/response}
mkdir -p lib/presentation/{app/pages,app/widgets,auth/bloc,auth/pages}
mkdir -p lib/presentation/{home/bloc,home/pages,home/widgets,profile/bloc,profile/pages}
mkdir -p assets/{images,icons,icon} docs

# Dependensi
flutter pub add flutter_bloc bloc freezed_annotation dartz http http_parser \
  shared_preferences path_provider google_fonts flutter_svg intl
flutter pub add -d build_runner freezed flutter_gen_runner flutter_lints flutter_launcher_icons

# Generate kode
dart run build_runner build --delete-conflicting-outputs
```

---

## 8. Konvensi Penamaan

| Item | Pola | Contoh |
|---|---|---|
| Folder & file | `snake_case` | `get_all_leaves_bloc.dart` |
| Halaman | `<nama>_page.dart` | `login_page.dart` |
| Widget fitur | nama deskriptif | `attendance_summary_card.dart` |
| Datasource | `<domain>_remote_datasource.dart` | `leave_remote_datasource.dart` |
| Model respons | `<nama>_response_model.dart` | `user_response_model.dart` |
| Model request | `<nama>_request_model.dart` | `create_leave_request_model.dart` |
| Folder bloc | nama use case, `snake_case` | `checkin_attendance/` |
| Kelas | `PascalCase` | `CheckinAttendanceBloc` |

Setiap folder yang isinya banyak file kecil sebaiknya punya **barrel file**
(`components.dart`, `constants.dart`, `extensions.dart`) yang di-`export` lagi
dari `core/core.dart`, sehingga di halaman cukup satu import:

```dart
import 'package:nama_app_baru/core/core.dart';
```

---

## 9. Urutan Menambah Fitur Baru

1. **Model** — buat `data/models/response/<fitur>_response_model.dart`
   dengan `fromMap` / `toMap`.
2. **Datasource** — buat `data/datasources/<fitur>_remote_datasource.dart`,
   satu method per endpoint, kembalikan `Either<String, T>`.
3. **BLoC** — buat `presentation/<fitur>/bloc/<use_case>/` berisi bloc + event +
   state, lalu jalankan `build_runner`.
4. **Halaman** — buat `presentation/<fitur>/pages/<nama>_page.dart`, konsumsi
   state dengan `BlocBuilder` / `BlocConsumer`.
5. **Widget** — pecah bagian UI berulang ke `presentation/<fitur>/widgets/`.
6. **Registrasi** — daftarkan BLoC di `main.dart` (global) atau di halaman (lokal).
