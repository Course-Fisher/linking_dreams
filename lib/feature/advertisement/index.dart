/// Barrel for the Advertisements feature — the promotional units served by
/// `GET /advertisements`, shown on Home and course detail, each with its own
/// detail page at `/advertisements/:id`.
///
/// Distinct from `HomeData.banners` (`GET /banners`, a separate inventory) and
/// from `ModuleType.ad` (a course-module slot card).
library;

export 'cubit/index.dart';
export 'data/index.dart';
export 'models/index.dart';
export 'presentation/index.dart';
export 'services/index.dart';
