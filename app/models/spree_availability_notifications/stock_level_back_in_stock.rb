# frozen_string_literal: true

module SpreeAvailabilityNotifications
  # Detects the moment a variant goes from "nothing purchasable" back to
  # "purchasable" and hands its id to the configured dispatcher.
  #
  # This is the per-variant rule Verona used on Spree 5 (ported from its
  # StockItemBackInStock concern). Spree 6's own `product.back_in_stock` event is
  # per product and only fires when every variant of the product was sold out,
  # so a single size returning would not notify its subscribers.
  module StockLevelBackInStock
    extend ActiveSupport::Concern

    included do
      after_commit :dispatch_back_in_stock_notifications,
                   on: %i[create update],
                   if: :variant_became_in_stock?
    end

    private

    def variant_became_in_stock?
      change = saved_change_to_count_on_hand
      return false unless change
      return false unless stock_location&.active?

      previous_count, current_count = change
      # A nil count (e.g. a freshly created stock level) is treated as 0
      delta = current_count.to_i - previous_count.to_i

      # Restocking only
      return false unless delta.positive?

      fresh_variant = ::Spree::Variant.find_by(id: variant_id)
      return false unless fresh_variant&.should_track_inventory?

      quantifier = ::Spree::Stock::Quantifier.new(fresh_variant)
      available_now = quantifier.available_stock - quantifier.reserved_quantity
      available_before = available_now - delta

      available_before <= 0 && available_now.positive?
    end

    def dispatch_back_in_stock_notifications
      return unless SpreeAvailabilityNotifications::AvailabilityNotification.not_synced.exists?(variant_id: variant_id)

      SpreeAvailabilityNotifications::Config.dispatcher.call(variant_id)
    end
  end
end
