/// The wire contract with the relay's verifier for ZigDash Plus
/// (docs/design/pro-subscription.md, stage 1): every route, field and error
/// name the app sends or reads for a Home's plan, in this one file, so a
/// difference with the server is reconciled in one place.
library;

/// Routes.
abstract final class RelayRoute {
  /// `POST`: admits a Home for a purchase. Body [RelayField.store],
  /// [RelayField.purchaseToken], [RelayField.startOver]; the answer also
  /// carries [RelayField.kind] and [RelayField.expiresAt].
  static const homes = '/v1/homes';

  /// `GET` (phone login): [RelayField.kind], [RelayField.expiresAt],
  /// [RelayField.ended], [RelayField.paymentIssue], [RelayField.people].
  static String home(String homeId) => '/v1/homes/$homeId';

  /// `POST` (phone login): binds the Home to a purchase. Body
  /// [RelayField.store], [RelayField.purchaseToken]; answers
  /// [RelayField.kind] and [RelayField.expiresAt].
  static String plan(String homeId) => '/v1/homes/$homeId/plan';

  /// `POST` (phone login): a founder's Home moves to a purchase. The
  /// server keeps it as an alias of [plan].
  static String upgrade(String homeId) => '/v1/homes/$homeId/upgrade';

  /// `POST` (phone login): a ticket for ZigDash Chat.
  static String chatTicket(String homeId) => '/v1/homes/$homeId/chat-ticket';

  /// `GET` (a person's login): the Home an invited person sees.
  static const peopleHome = '/v1/people/home';
}

/// Field names, in requests and answers.
abstract final class RelayField {
  static const store = 'store';
  static const purchaseToken = 'purchaseToken';
  static const product = 'product';
  static const upgrade = 'upgrade';
  static const startOver = 'start_over';
  static const kind = 'kind';
  static const expiresAt = 'expires_at';
  static const ended = 'ended';
  static const paymentIssue = 'payment_issue';

  /// A Home's status: true when People can be turned on for it.
  static const people = 'people';
  static const error = 'error';

  /// `GET /v1/people/home`: true while the Home's plan has ended.
  static const planEnded = 'plan_ended';

  /// A press's answer: why it wasn't done.
  static const why = 'why';
}

/// The product a purchase token belongs to ([RelayField.product]).
/// Without `product`, the server checks Pro only.
abstract final class RelayProduct {
  static const pro = 'zigdash_pro';
  static const plus = 'zigdash_plus';
}

/// What a Home is ([RelayField.kind]); JSON null is a Home of today's Pro.
abstract final class RelayKind {
  static const founder = 'founder';
  static const plus = 'plus';
}

/// The store a purchase token comes from ([RelayField.store]).
abstract final class RelayStore {
  static const play = 'play';
  static const apple = 'apple';
  static const founder = 'founder';
}

/// Error names ([RelayField.error], and [RelayField.why] for a press).
abstract final class RelayError {
  /// 402: a founder's pass has ended.
  static const passEnded = 'pass_ended';

  /// 402 on invites, links and the chat ticket, and a press's `why`: the
  /// Home's plan has ended.
  static const planEnded = 'plan_ended';

  /// 402 from `/plan` with a Pro token: the store says the purchase isn't valid.
  static const noPurchase = 'no_purchase';

  /// 402 from `POST /v1/homes` or `/plan` with a Plus token: Play knows no valid plan.
  static const noPlan = 'no_plan';

  /// 409 from `/plan`: the Home is one of today's Pro and is never changed.
  static const homeIsOwner = 'home_is_owner';

  /// 409 from `/plan` without `upgrade: true`: the Home is a founder's pass.
  static const homeIsFounder = 'home_is_founder';

  /// 409 from `/plan`: the Home has a valid plan from another purchase.
  static const homeHasPlan = 'home_has_plan';

  /// 409 from `/plan`: this purchase already has a Home.
  static const purchaseHasHome = 'purchase_has_home';

  /// 409 from `POST /v1/homes`: the purchase's Home already has a phone.
  static const homeInUse = 'home_in_use';

  /// 410: the relay deleted the Home.
  static const deleted = 'deleted';
}

/// Status codes with a meaning of their own.
abstract final class RelayStatus {
  /// On any plus request: the server has Plus switched off, or the store
  /// didn't answer it. "Try again later", never "locked".
  static const tryLater = 503;
}

/// An ended Home is kept this long after its end before the relay deletes
/// it; the ended screens show that date.
const relayKeptFor = Duration(days: 90);
