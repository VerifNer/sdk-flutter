/// Guided identity document and selfie capture for the VerifNer
/// verification API.
///
/// Your server opens a session with its secret key and hands the app the
/// session's `id` and `client_token` (15 minutes, single use). The app never
/// holds a secret key, and the verdict it may show is for display only: your
/// server decides from the webhook or `GET /v1/sessions/:id`.
///
/// This release holds the headless client, [VerifNerClient]; the guided
/// screens come next.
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
export 'src/core/flow.dart' show NfcState;
export 'src/core/liveness.dart';
export 'src/core/retry.dart' show RetryReason;
export 'src/nfc/chip_data.dart';
export 'src/nfc/chip_reader.dart';
export 'src/nfc/mrz_key.dart';
export 'src/version.dart';
