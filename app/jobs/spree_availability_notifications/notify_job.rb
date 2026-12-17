# frozen_string_literal: true

module SpreeAvailabilityNotifications
  # Sends the "back in stock" e-mail to every subscriber of a variant that has
  # not been notified yet and stamps `synced_at` right after each delivery, so a
  # retry never mails the same subscriber twice.
  class NotifyJob < ::Spree::BaseJob
    queue_as { SpreeAvailabilityNotifications.queue }

    # Safe to replay: rows are stamped one by one.
    retry_on StandardError, wait: :polynomially_longer, attempts: 5

    def perform(variant_id)
      variant = ::Spree::Variant.find_by(id: variant_id)
      return unless variant

      # Snapshot first, so rows created while sending wait for the next run.
      notifications = AvailabilityNotification.not_synced.where(variant_id: variant.id).order(:id).to_a
      failures = []

      notifications.each do |notification|
        ::Spree::AvailabilityNotificationMailer.back_in_stock_email(notification).deliver_now
        notification.update_column(:synced_at, Time.current) # rubocop:disable Rails/SkipsModelValidations
      rescue StandardError => e
        Rails.error.report(e, source: 'spree_availability_notifications',
                              context: { availability_notification_id: notification.id })
        failures << e
      end

      raise failures.first if failures.any?
    end
  end
end
