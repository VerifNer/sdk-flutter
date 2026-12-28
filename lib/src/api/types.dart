// The shapes the client-token routes return, as documented in the VerifNer
// API reference (docs.verifner.com, `GET /openapi.json`). Parsing is lenient:
// a value this version does not know becomes `unknown` or null, never a
// crash, so the API can grow without breaking published apps.

String? _string(Object? v) => v is String ? v : null;
bool? _bool(Object? v) => v is bool ? v : null;

/// The verdict as the app receives it. Your server decides from the webhook
/// or `GET /v1/sessions/:id`, never from this.
enum Verdict {
  /// Every check passed.
  verified,

  /// A person at your organisation should look.
  review,

  /// The document or the face did not hold.
  rejected,

  /// A verdict this version of the SDK does not know.
  unknown;

  /// From the API's value.
  static Verdict fromWire(Object? v) => switch (v) {
        'verified' => verified,
        'review' => review,
        'rejected' => rejected,
        _ => unknown,
      };
}

/// The answer to an upload, for display only.
final class VerificationResult {
  /// The answer to an upload.
  const VerificationResult({
    required this.id,
    required this.verdict,
    required this.score,
    required this.documentType,
    required this.latency,
    required this.createdAt,
  });

  /// From the API's JSON.
  factory VerificationResult.fromJson(Map<String, Object?> j) =>
      VerificationResult(
        id: _string(j['id']) ?? '',
        verdict: Verdict.fromWire(j['verdict']),
        score: (j['score'] is num) ? (j['score']! as num).toDouble() : 0,
        documentType: _string(j['document_type']) ?? 'unknown',
        latency: Duration(
          milliseconds:
              (j['latency_ms'] is num) ? (j['latency_ms']! as num).round() : 0,
        ),
        createdAt: DateTime.tryParse(_string(j['created_at']) ?? ''),
      );

  /// The verification's id (`vrf_…`), to look it up from your server.
  final String id;

  /// For display only.
  final Verdict verdict;

  /// The weighted score of the checks, 0 to 1.
  final double score;

  /// `passport`, `cni` or `unknown`.
  final String documentType;

  /// How long the API took.
  final Duration latency;

  /// When the verification was recorded.
  final DateTime? createdAt;
}

/// How the flow looks for an Entreprise application, sent by the API with
/// the session (set in the console, Personnalisation). The app's own colours
/// and fonts go in the flow's appearance.
final class Branding {
  /// How the flow looks.
  const Branding({
    this.color,
    this.radius,
    this.theme,
    this.logo,
    this.titleColor,
    this.showWelcome,
    this.showProgress,
    this.showSecured,
    this.appName,
    this.privacyUrl,
    this.welcomeTitle,
    this.welcomeHelp,
    this.start,
  });

  /// From the API's JSON.
  factory Branding.fromJson(Map<String, Object?> j) {
    final texts = j['texts'];
    final t = texts is Map<String, Object?> ? texts : const <String, Object?>{};
    return Branding(
      color: _string(j['color']),
      radius: _string(j['radius']),
      theme: _string(j['theme']),
      logo: _string(j['logo']),
      titleColor: _bool(j['title_color']),
      showWelcome: _bool(j['show_welcome']),
      showProgress: _bool(j['show_progress']),
      showSecured: _bool(j['show_secured']),
      appName: _string(j['app_name']),
      privacyUrl: _string(j['privacy_url']),
      welcomeTitle: _string(t['welcome_title']),
      welcomeHelp: _string(t['welcome_help']),
      start: _string(t['start']),
    );
  }

  /// `#RRGGBB`: buttons, progress, selection, accents.
  final String? color;

  /// `pill`, `soft` or `square`.
  final String? radius;

  /// `light` or `dark`.
  final String? theme;

  /// Image URL or data URL, shown on the welcome screen.
  final String? logo;

  /// Titles in [color].
  final bool? titleColor;

  /// Show the welcome screen.
  final bool? showWelcome;

  /// Show the progress bar.
  final bool? showProgress;

  /// Show the « Sécurisé par VerifNer » line.
  final bool? showSecured;

  /// Public name, in the consent line and on the last screen.
  final String? appName;

  /// The organisation's privacy policy.
  final String? privacyUrl;

  /// Replaces the welcome title.
  final String? welcomeTitle;

  /// Replaces the welcome help line.
  final String? welcomeHelp;

  /// Replaces the start button's label.
  final String? start;
}

/// Live or test, decided by the key that opened the session.
enum SessionMode {
  /// Billed, images kept as the organisation set.
  live,

  /// Free, images never stored.
  test,
}

/// Where the session stands.
enum SessionStatus {
  /// Waiting for the photos.
  pending,

  /// The photos went through.
  completed,

  /// Past its 15 minutes.
  expired,

  /// A status this version of the SDK does not know.
  unknown,
}

/// `GET /v1/sessions/:id/client`: what the SDK checks before opening the
/// camera.
final class ClientSession {
  /// The session as the app sees it.
  const ClientSession({
    required this.id,
    required this.mode,
    required this.status,
    required this.documentType,
    required this.expiresAt,
    this.training = false,
    this.branding,
  });

  /// From the API's JSON.
  factory ClientSession.fromJson(Map<String, Object?> j) {
    final b = j['branding'];
    return ClientSession(
      id: _string(j['id']) ?? '',
      mode: j['mode'] == 'live' ? SessionMode.live : SessionMode.test,
      status: switch (j['status']) {
        'pending' => SessionStatus.pending,
        'completed' => SessionStatus.completed,
        'expired' => SessionStatus.expired,
        _ => SessionStatus.unknown,
      },
      documentType: switch (j['document_type']) {
        'cni' => DocumentType.cni,
        'passport' => DocumentType.passport,
        _ => null,
      },
      expiresAt: DateTime.tryParse(_string(j['expires_at']) ?? ''),
      training: j['training'] == true,
      branding: b is Map<String, Object?> ? Branding.fromJson(b) : null,
    );
  }

  /// The session's id (`ses_…`).
  final String id;

  /// Live or test.
  final SessionMode mode;

  /// Where the session stands.
  final SessionStatus status;

  /// The document your server asked for, or null to let the person choose.
  final DocumentType? documentType;

  /// When the client token stops working.
  final DateTime? expiresAt;

  /// The organisation lets VerifNer keep a pseudonymised copy of the
  /// document; the consent line says so.
  final bool training;

  /// How the flow looks, for an Entreprise application.
  final Branding? branding;
}

/// The documents the flow photographs.
enum DocumentType {
  /// A card with a back: the AES/ECOWAS card or another ID card.
  cni('cni'),

  /// The older one-page Nigerien card: no back, sent as a `cni`.
  cniOld('cni_old'),

  /// A passport's data page.
  passport('passport');

  const DocumentType(this.wire);

  /// The API's value.
  final String wire;
}

/// A side of the document.
enum Side {
  /// The side with the portrait.
  front,

  /// The other side, with the MRZ on a card.
  back,
}

/// What the photo check saw, or [ok].
enum PrecheckAnswer {
  /// Nothing to correct.
  ok(null),

  /// The photo shows no identity document.
  notADocument('not_a_document'),

  /// The other side of the document.
  wrongSide('wrong_side'),

  /// Part of the document is outside the photo.
  cutOff('cut_off'),

  /// Something covers the document.
  obstructed('obstructed'),

  /// A reflection hides part of the document.
  glare('glare'),

  /// The text cannot be read.
  illegible('illegible');

  const PrecheckAnswer(this.wire);

  /// The API's `issue`, null for [ok].
  final String? wire;
}

/// An error the API answered with.
final class ApiError {
  /// An error the API answered with.
  const ApiError(this.code, this.message);

  /// E.g. `session_expired`, or `http_<status>` when the API gave none.
  final String code;

  /// For logs, in English; never shown to the person as is.
  final String message;

  @override
  String toString() => 'ApiError($code)';
}

/// A local image file, as a camera or a picker returns it.
final class ImageFile {
  /// A local image file.
  const ImageFile(this.path, {this.width, this.height, this.mirrored = false});

  /// Its path on the device.
  final String path;

  /// In pixels, when known.
  final int? width;

  /// In pixels, when known.
  final int? height;

  /// Flipped left to right compared with the camera's photos: a preview
  /// snapshot that copies a mirrored front-camera preview.
  final bool mirrored;
}
