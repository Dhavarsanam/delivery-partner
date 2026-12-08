# Firestore & Storage security rules — REQUIRED

> **MANUAL ACTION REQUIRED.** The live `firestore.rules` / `storage.rules`
> are **not in this repo** — they belong to the back-office / customer
> project. This file enumerates every read/write/delete the delivery app
> performs and the constraint the rules **must** enforce. The delivery
> client already re-checks ownership/state before its writes
> (defence-in-depth), but **the client cannot be trusted** — a modified
> APK can call Firestore directly. Verify each rule below is present.
>
> Reference rule bodies are in `firestore.rules.reference` and
> `storage.rules.reference`. They are **not** wired into `firebase.json`
> and must be reconciled with the existing rules before any deploy.

Let `me()` = `request.auth.uid`, and assume every rule first requires
`request.auth != null`.

## `delivery_users/{uid}`

| Op | Where | Required rule |
|----|-------|---------------|
| read | profile, home, services | `uid == me()` (a partner reads only their own doc). Transfer/partner-picker needs to read *other* partners — restrict that to `isOnline == true` and only the fields `name, area, isOnline, uid`. |
| create/update: `name, phone, email, area, verificationStatus, documents, fcmToken, platform, bank*` | signup, verification gate, profile edit, FCM | `uid == me()` **and** the write does **not** touch `totalDeliveries, totalEarnings, totalCollections, collectionCount, totalRejections, rating, status, verificationStatus→approved`. |
| update: `totalDeliveries += 1`, `totalEarnings += 40/30`, `totalCollections += amt`, `collectionCount += 1`, `totalRejections += 1` | `updateStatus`, `markDelivered`, `recordCollection`, `rejectOrder` | **🔴 SEE "Running totals" below.** These are currently written **by the client**. Either move them server-side, or the rule must allow *only* `increment(40)` / `increment(30)` / `increment(1)` deltas **and** cross-check against the order/assignment being delivered — which a rule can't really do. |
| `verificationStatus`, `rejectionReason`, `status` | (admin only) | Deny writes from delivery clients; admin SDK / console only. |

## `orders/{orderId}`

| Op | Where | Required rule |
|----|-------|---------------|
| read one / list `status == 2 && assignedPartnerId == ''` | available-orders tab, new-order listener | any authenticated partner (with `verificationStatus == 'approved'`). |
| read `assignedPartnerId == me()` | my orders, home, earnings, tracking map | ok. |
| update → claim (`assignedPartnerId: me()`, `status: 3`) | `acceptOrder` (txn) | `resource.data.status == 2 && resource.data.assignedPartnerId == '' && request.resource.data.assignedPartnerId == me()`. |
| update `reachedRestaurant/pickedUp/reachedCustomer/*At` | checkpoint buttons | `resource.data.assignedPartnerId == me() && resource.data.status == 3`. |
| update `status: 4, deliveredAt` | `updateStatus` | `resource.data.assignedPartnerId == me() && resource.data.status == 3 && resource.data.reachedCustomer == true`. |
| update → reject (`assignedPartnerId: ''`, `status: 2`) | `rejectOrder` | `resource.data.assignedPartnerId == me() && resource.data.status == 3`. |
| update `assignedPartnerId` → another uid | `acceptTransfer` (txn) | `resource.data.assignedPartnerId == <request sender> && exists(matching accepted transfer_request)` — hard to express fully; at minimum `request.resource.data.assignedPartnerId == me()` and the previous assignee is a real partner. |
| update `partnerLat/partnerLng` | location service | `resource.data.assignedPartnerId == me() && resource.data.status == 3`; **reject any other field in the same write.** |
| delete | never | deny for all clients. |
| customer/price fields (`totalAmount`, `items`, `userPhone`, …) | (customer app) | delivery clients must **never** write these. Rule: the delivery write's changed keys ⊆ an allow-list of delivery fields. |

## `transfer_requests/{id}`

| Op | Where | Required rule |
|----|-------|---------------|
| create | `requestOrderTransfer` / `requestWeeklyTransfer` | `request.resource.data.fromPartnerId == me()`, `status == 'pending'`, `toPartnerId != me()`, and (ideally) the referenced order/assignment is currently `assignedPartnerId == me()`. |
| read | incoming/sent tabs, badge | `fromPartnerId == me() || toPartnerId == me()`. |
| update → `accepted` + `respondedAt` | `acceptTransfer` | `resource.data.toPartnerId == me() && resource.data.status == 'pending'`. |
| update → `rejected` + `rejectReason` | `rejectTransfer` | `resource.data.toPartnerId == me() && resource.data.status == 'pending'`. |
| update → `cancelled` | `cancelRequest` | `resource.data.fromPartnerId == me() && resource.data.status == 'pending'`. |
| delete | never | deny. |

**Abuse to block:** a partner writing `fromPartnerId` = someone else; a
partner rejecting/cancelling a request that isn't theirs; creating a
transfer for an order they don't hold.

## `subscription_collections/{id}` & weekly assignments

| Op | Where | Required rule |
|----|-------|---------------|
| create | `recordCollection` | `request.resource.data.partnerId == me()`, `status == 'collected'`, and **`amount` must equal the price on the referenced subscription/assignment doc** — not a client value. See "Collection amount" below. |
| read `partnerId == me()` | earnings → collections | ok. |
| `weekly_assignments/*` (both paths) update `dailyDeliveries`, `status`, `partnerId`, `paymentCollected` | `markDelivered/markMissed`, `acceptAssignment`, transfer | `resource.data.partnerId == me()` (except claiming a `pending_assignment` with empty `partnerId`). Deny writes to `planTitle`, `weekStart/End`, customer fields. |

## `chats/{chatId}` + `chats/{chatId}/messages/{msgId}`

`chatId == orderId` (guessable). Rules **must** gate on the order:

```
allow read, write: if isPartnerOfOrder(chatId) || isCustomerOfOrder(chatId);
// isPartnerOfOrder(o) => get(/orders/$(o)).data.assignedPartnerId == me()
```

- message create: `request.resource.data.senderId == me()`, `senderType == 'partner'`.
- Deny edits/deletes of existing messages.

## Storage

| Path | Op | Required rule |
|------|----|---------------|
| `verification/{uid}/license.jpg`, `.../rc.jpg` | write | `uid == me()`; read: `uid == me()` or admin. |
| `chat_images/{chatId}/{file}` | write | requester is the partner or customer of order `chatId` (mirror the chat rule); content-type `image/*`; **size cap** (e.g. `< 5 * 1024 * 1024`). read: same participants. |

---

## 🔴 Design-level issues the rules cannot fully fix

### Running totals on `delivery_users`
`totalEarnings`, `totalDeliveries`, `totalCollections`, `totalRejections`
are **incremented by the delivery client**. Even a perfectly-scoped rule
("a partner may only `increment` their own totals") lets a modified client
call the increment without an actual delivery. **These fields must not be
used to calculate real payouts.** Options, in order of preference:
1. Move the increments into a Cloud Function that triggers on
   `orders/{id}` `status → 4` (and on `subscription_collections` create).
   The client stops writing them entirely; the rule denies all client
   writes to those fields.
2. At payout time, compute from source of truth:
   `count(orders where assignedPartnerId == p && status == 4) * 40` for the
   period, plus the subscription deliveries — ignore the cached totals.

### Collection amount
`recordCollection` takes `amount` from a **hard-coded price table in the
Flutter client** (`weeklyAmounts` / `monthlyAmounts` in
`weekly_assignments_screen.dart`) because the assignment doc carries no
price field. A partner can therefore record any amount. Fix: the customer
app / admin must write the subscription price onto the assignment doc, the
client must read it (not guess), and the rule must assert
`request.resource.data.amount == get(assignment).data.price`.

### iOS Firebase
Not configured (`firebase_options.dart` throws on iOS). See
`ios/Runner/FIREBASE_SETUP.md`.
