/// Guided identity document and selfie capture for the VerifNer
/// verification API.
///
/// Your server opens a session with its secret key and hands the app the
/// session's `id` and `client_token` (15 minutes, single use). The app never
/// holds a secret key, and the verdict it may show is for display only: your
/// server decides from the webhook or `GET /v1/sessions/:id`.
///
/// [VerifNerFlow] is the guided flow, a widget to put on a screen;
/// [VerifNerClient] the same calls without the screens. Everything exported
/// here is the supported API; the rest of the package may change in any
/// release.
library;

export 'src/api/client.dart'
    show
        UploadFiles,
        UploadOptions,
        VerifNerClient,
        VerifyFailed,
        VerifyOutcome,
        VerifySent,
        insecureApiUrl,
        mrzKeyTimeout,
        precheckTimeout,
        uploadMax,
        uploadStall;
export 'src/api/errors.dart';
export 'src/api/types.dart';
export 'src/core/face.dart' show builtinFaceModel;
export 'src/core/flow.dart' show FlowStep, NfcPolicy, NfcState;
export 'src/core/liveness.dart' show Direction, LivenessBurst;
export 'src/core/retry.dart' show RetryReason;
export 'src/core/theme.dart' show Appearance, AppearanceColors, ThemeChoice;
export 'src/l10n/copy.dart' show Lang;
export 'src/nfc/chip_data.dart';
export 'src/nfc/chip_reader.dart';
export 'src/nfc/mrz_key.dart';
export 'src/ui/country.dart' show defaultFlagsUrl;
export 'src/ui/verifner_flow.dart';
export 'src/version.dart';
