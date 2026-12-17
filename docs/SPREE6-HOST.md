# Host changes for Verona (Spree 6.1.1 + Next.js)

Gem branch `spree-6`. No migration: `availability_notifications` already exists
(`db/migrate/20260707092205_create_availability_notification.spree_availability_notifications.rb` in the app stays; do not
re-run `railties:install:migrations` for it again, the gem's migration is the same file).

## Rails app (backend)

1. `Gemfile`: point `spree_availability_notifications` at the `spree-6` branch (same git source, `branch: 'spree-6'`). Do not add `spree_admin`.
2. Delete (the gem owns the trigger now):
   * `app/models/concerns/spree/stock_item_back_in_stock.rb`
   * `config/initializers/spree_stock_item_back_in_stock.rb`
   Keeping both would enqueue twice (the gem's concern and the host's).
3. Delivery - choose one (needs the owner's decision; inventory 04-gemy 5.5):
   * **A. Spree 6 mail (gem default).** Delete `app/jobs/sync_notifications_job.rb` and `spec/jobs/sync_notifications_job_spec.rb`; the
     external fulfilment must stop mailing `availability_notification` messages or customers get two mails. Confirm the wording of
     `config/locales/{pl,en}.yml` -> `spree.availability_notification_mailer.back_in_stock_email.*`, optionally override per store through
     the host locales. Check mail settings (`mail_from_address`, SMTP/SparkPost sender in Spree 6 `Spree::Store`), the store's default
     market locale (`pl`) and `storefront_url` (must be the Next.js host; the link is `<storefront_url>/products/<slug>`).
   * **B. Keep RabbitMQ to fulfilment (decision D9, byte-identical message).** Keep `SyncNotificationsJob` unchanged and add
     `config/initializers/availability_notifications.rb`:
     ```ruby
     Rails.application.config.after_initialize do
       SpreeAvailabilityNotifications::Config.dispatcher = ->(variant_id) { SyncNotificationsJob.perform_async(variant_id) }
     end
     ```
     In the job `variant.slug` and `variant.name` still work on Spree 6 (`Spree::Variant` delegates them to the product);
     the payload is `availability_notification.serializable_hash` + `url` + `name` and must stay identical.
4. Remove from the app everything that rendered or consumed the Spree 5 front: `app/views/themes/verona/spree/products/_add_to_cart_button.html.erb`
   and `page_sections/_product_details.html.erb` parts for the panel, `_add_to_waitlist`, Stimulus `availability_trigger_controller.js`,
   `app/javascript/controllers/index.js` registration, `custom.css` rules for `.availability-notification-*` (this is Next.js work now).
5. `config/locales/{pl,en}.yml` keys `availability_notification_button`, `request_retention_notice`, panel texts: move to the storefront
   i18n (values in the gem's `spree.availability_notifications.views.panel.*`).
6. Permissions (D13): grant `read_availability_notifications` to the staff roles that saw "Powiadomienia o dostępności" in settings
   (Roles in the dashboard, or `Spree::Role#permissions` in a data task). Staff with `write_all`/admin role have it.
7. Specs: `spec/sidekiq/publisher_service_spec.rb` stays under option B only.
8. No flags to port; no data migration. Existing rows with `synced_at IS NULL` will be mailed at the next restock of their variant
   (as before). If the owner does not want a burst of mails for old requests after cutover, stamp them in a one-off data task before enabling A.
9. Note on retention: the storefront promises "stored for 3 months" but the app has no purge job today (not in the gem either). Open point.

## Next.js storefront

Replace the Rails panel. Uses the Store API with the publishable key (`@spree/sdk` has no method for this endpoint; call it with
`fetch` from a server action or add a small client wrapper).

* PDP: when the selected variant is not purchasable (`in_stock`/`backorderable` false - the same condition `_add_to_cart_button` used)
  show the "Powiadom mnie o dostępności" button, which opens a side panel with texts from the `panel.*` keys: notice (`sign_up_notice`),
  email input (`email_label`, `email_placeholder`), submit (`notify_me`), retention notice, success (`email_saved`, `continue_shopping`).
  Prefill and hide the e-mail field for a signed-in customer (the API accepts an empty `email` then).
* Request: `POST {API}/api/v3/store/availability_notifications` with headers `X-Spree-Api-Key: <publishable key>` and, when logged in,
  `Authorization: Bearer <customer JWT>`; body `{ "email": "...", "variant_id": "<variant prefixed id>" }` (preferred; options are derived on the server)
  or `{ "email", "sku", "options": { "<option type name>": "<option value name>" } }` as the Rails front sent today.
* Response: `204` -> show success. `422` -> `error.code === 'variant_not_found'` generic error; `validation_error` -> show the e-mail message from
  `error.details`. `429` -> too many requests (new, the endpoint is rate limited per IP and per key).
* Same URL rules as everywhere (D5); nothing in the storefront URLs changes for this feature.

## Dashboard (spree_dashboard plugin, later)

TypeScript plugin: settings page + navigation entry "Powiadomienia o dostępności" with date filter (day/week/month/custom), the
grouped table (`GET /api/v3/admin/availability_notifications`), a detail drawer (`GET .../:variant_id?variant_options=...`) and a
CSV button (`GET .../export`). Required permission `read_availability_notifications`.
