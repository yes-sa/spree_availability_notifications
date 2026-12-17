# spree_availability_notifications on Spree 6.1 - design note

Gem: "notify me when back in stock" (Verona inventory rows: 01-sklep #72 and #152, 02-panel C11, 04-gemy section 5).
Branch `spree-6`. Data model and existing records are **unchanged** (table `availability_notifications`:
`receiver_email`, `variant_id`, `variant_options` jsonb, `synced_at`, timestamps; no new migration).

## What Spree 6 removed and where it went

| Spree 5 part of the gem | Spree 6 |
|---|---|
| ERB panel `products/_availability_notification_panel`, Stimulus controller, `_head` partial, importmap, assets | Gone. The Next.js storefront renders the form (see SPREE6-HOST.md). Panel strings stay in `config/locales/{pl,en}.yml` (`spree.availability_notifications.views.panel.*`) as the text source. |
| `Spree::Admin::AvailabilityNotificationsController` + ERB index/show, settings nav entry | Admin API (below) for a future `spree_dashboard` plugin. `spree_admin` dependency dropped. |
| `POST /api/v3/availability_notifications` (5.4 API, no key) | `POST /api/v3/store/availability_notifications` (Store API, publishable key). |
| Trigger and mail lived in the host app (`StockItemBackInStock`, `SyncNotificationsJob` -> RabbitMQ -> external fulfilment sends the mail) | Trigger moved into the gem; mail sent by Spree 6 `spree_emails` (Liquid/MJML). The RabbitMQ route stays available (below). |

## 1. Subscribe endpoint (Store API v3)

`POST /api/v3/store/availability_notifications`, `X-Spree-Api-Key: pk_...`, optional `Authorization: Bearer <customer JWT>`.
Controller `Spree::Api::V3::Store::AvailabilityNotificationsController < Store::BaseController`:
`allow_guest_storefront_access!`, IP rate limit (`rate_limit_register`) and per-server-key limit, like newsletter subscribers
(inventory 04-gemy 5.2 asked for rate limiting; today there is none).

Body (flat):

```json
{ "email": "a@b.pl", "variant_id": "variant_xxx" }
{ "email": "a@b.pl", "sku": "PIE-123", "options": { "size": "16" } }
```

* Variant by Spree 6 prefixed id (`variant_id`) **or** by SKU plus option hash (as on Spree 5; options narrow the SKU,
  match option type name and option value `name`/`label`, case-insensitive).
* The Spree 5 wrapped body `{ availability_notification: { email, variant: { sku, options } } }` is still accepted.
* Guest: `email` required. Signed-in customer: `email` may be omitted and the customer's e-mail is used (an explicit `email` wins).
* With `variant_id` and no `options` the variant's own option values are stored in `variant_options`
  (so the admin grouping is the same as for SKU-based requests).
* Responses: `204` on success (unchanged). Errors use the Spree 6 envelope `{ "error": { "code", "message", "details" } }`:
  `variant_not_found` (422), `validation_error` (422, e.g. invalid or missing e-mail, details per field).
  Spree 5 returned `{ "errors": [...] }`; the storefront must read the new shape.
* Duplicates are not collapsed (as today): every request stores a row, and every row is mailed.

## 2. Trigger: stock returns

`SpreeAvailabilityNotifications::StockLevelBackInStock` is included into `Spree::StockLevel` (`Spree::StockItem` is a 6.x
alias of it) and runs `after_commit` on create/update. It is the host's `StockItemBackInStock` concern ported 1:1:

* only when `count_on_hand` increased and the stock location is active,
* only for tracked variants (`should_track_inventory?`),
* purchasable stock = `Quantifier#available_stock - reserved_quantity`; fires when it was `<= 0` before the change and is `> 0` now
  (so a variant that still has units in another location, or only reserved units, does not fire),
* only when somebody waits (`not_synced` rows exist for the variant).

Why not Spree 6's native `product.back_in_stock` event: it is published per **product**, only when no variant of the
product was in stock or backorderable and one becomes so (`StockMovement::CustomEvents`). A single size returning while
other sizes are on hand would never notify its subscribers, which is what Verona does today. The model hook reproduces the
per-variant rule exactly and has the same transactional semantics as before.

Fire -> `SpreeAvailabilityNotifications::Config.dispatcher.call(variant_id)`. Default dispatcher enqueues
`SpreeAvailabilityNotifications::NotifyJob`. A host can replace it (see 3).

## 3. E-mail (Spree 6 email system)

Spree 6 ignores ERB mailer views; emails are Liquid templates rendered to MJML by `Spree::BaseMailer#mail_template`.

* `Spree::AvailabilityNotificationMailer < Spree::BaseMailer#back_in_stock_email(notification)`.
* Template `app/views/spree/availability_notification_mailer/back_in_stock_email.liquid` (front matter subject + MJML body),
  wrapped in the store layout (logo, header, footer, brand colours) by Spree. Texts via `{{ '...' | t }}`, keys under
  `spree.availability_notification_mailer.back_in_stock_email.*` (pl, en). Locale = the store's default market locale.
* Content: product name, chosen options (from `variant_options`, e.g. "Rozmiar: 16"), button and plain link to the storefront
  URL `<store.storefront_url>/products/<product.slug>` (URLs stay as today), disclaimer that the mail is sent once.
  The old mail was composed by the external fulfilment system from the RabbitMQ payload (`url`, `name`); its exact wording is
  not in this repository, so the texts here are new and must be confirmed by the owner.
* `NotifyJob.perform(variant_id)`: snapshot `not_synced` rows of the variant, `deliver_now` each and set `synced_at` right after
  (retry-safe, never mails twice; a failing address is reported through `Rails.error`, the rest still go out, the job re-raises so it
  is retried for the remaining rows).
* `synced_at` keeps its meaning: "handed to delivery".

Alternative delivery (keeps decision D9 - the RabbitMQ message contract byte-for-byte): the host replaces the dispatcher and
keeps its `SyncNotificationsJob`, in which case the gem sends no mail:

```ruby
SpreeAvailabilityNotifications::Config.dispatcher = ->(variant_id) { SyncNotificationsJob.perform_async(variant_id) }
```

Not implemented (listed in the report): registering the template as a merchant-editable email in the dashboard
(`Spree.editable_email_templates.register`, needs a sample-data class) and an ActionMailer preview.

## 4. Admin API (for a dashboard plugin)

Scope `availability_notifications` registered in `Spree.permissions` (group `catalog`, read only): grants `read_availability_notifications`
to staff roles and secret API keys. Controller `Spree::Api::V3::Admin::AvailabilityNotificationsController < Admin::BaseController`:

| Route | Replaces |
|---|---|
| `GET /api/v3/admin/availability_notifications?range=day\|week\|month\|custom\|all&from=&to=&page=&limit=` | admin `index`: grouped by variant + options: `variant_id`, `sku`, `variant_options`, `notifications_count`, `last_created_at`, newest first; `meta` has page/limit/count/pages |
| `GET /api/v3/admin/availability_notifications/:variant_id?variant_options={json}&range=` | admin `show`: subscribers of one group (`id`, `receiver_email`, `synced_at`, `created_at`) |
| `GET /api/v3/admin/availability_notifications/export(.csv)?range=` | new: CSV of all rows (variant id, sku, name, options, e-mail, created, synced) |

Rows are limited to variants of the request's store. A future `spree_dashboard` plugin only needs a settings page + nav
entry that calls these (TypeScript, not part of this gem).

## 5. Gem structure

* `spree ~> 6.1` (brings `spree_api` and `spree_emails`); `spree_admin`, importmap, assets, ERB views removed.
* `Spree::Variant` decorator (`has_many :availability_notifications`) and the `StockLevel` concern are attached in the
  engine's `to_prepare`; no master-variant assumptions (lookup is by SKU/prefixed id over all variants).
* Specs: self-contained `spec_helper` (spree_dev_tools 0.6 is Spree 5 oriented and was dropped), dummy app in `spec/dummy`
  generated with `DB=postgres rake test_app`, database `spree6_availability_test`.
