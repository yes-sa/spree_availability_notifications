module Spree
  # "The product you asked about is available again" for a subscriber of
  # SpreeAvailabilityNotifications::AvailabilityNotification. Rendered from the
  # Liquid/MJML template next to the other Spree e-mails.
  class AvailabilityNotificationMailer < BaseMailer
    def back_in_stock_email(availability_notification)
      variant = availability_notification.variant
      product = variant.product
      store = product.store || Spree::Store.default
      @current_store = store

      with_store_locale(store) do
        mail_template(
          {
            product: { name: product.name, url: product_url(store, product) },
            variant: { sku: variant.sku, options: options_for(availability_notification) }
          },
          to: availability_notification.receiver_email,
          store_url: store.formatted_url
        )
      end
    end

    private

    # Storefront product URLs stay `/products/:slug` (Verona keeps its URLs).
    def product_url(store, product)
      "#{store.storefront_url.to_s.chomp('/')}/products/#{product.slug}"
    end

    def options_for(availability_notification)
      (availability_notification.variant_options || {}).map { |name, value| { name: name.to_s, value: value.to_s } }
    end
  end
end
