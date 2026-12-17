# frozen_string_literal: true

module Spree
  module Api
    module V3
      module Store
        # POST /api/v3/store/availability_notifications
        #
        # "Notify me when back in stock", for a guest or a signed-in customer.
        # The variant is named either by its prefixed id (`variant_id`) or, as on
        # Spree 5, by `sku` plus an `options` hash ({ "size" => "16" }).
        # The e-mail address is the one in the body; a signed-in customer may
        # leave it out and the customer's own address is used.
        class AvailabilityNotificationsController < Store::BaseController
          allow_guest_storefront_access!
          rate_limit to: Spree::Api::Config[:rate_limit_register],
                     within: Spree::Api::Config[:rate_limit_window].seconds,
                     store: Rails.cache,
                     only: [:create],
                     by: :client_ip,
                     with: -> { render_rate_limited(limit: Spree::Api::Config[:rate_limit_register]) }
          rate_limit_per_server_key 'availability_notifications', only: [:create]

          # POST /api/v3/store/availability_notifications
          def create
            ::SpreeAvailabilityNotifications::CreateAvailabilityNotificationService.call(
              email: notification_params[:email].presence || current_user&.email,
              variant_id: notification_params[:variant_id],
              variant_sku: notification_params[:sku],
              variant_options: notification_params[:options]
            )

            head :no_content
          rescue ::SpreeAvailabilityNotifications::CreateAvailabilityNotificationService::CreateAvailabilityNotificationServiceError => e
            capture_exception(e)
            render_error(code: 'variant_not_found', message: e.message, status: :unprocessable_content)
          rescue ::ActiveRecord::RecordInvalid => e
            capture_exception(e)
            render_errors(e.record.errors)
          end

          private

          # Accepts both the flat body and the Spree 5 body, which wrapped the
          # variant: { availability_notification: { email:, variant: { sku:, options: } } }.
          def notification_params
            @notification_params ||= begin
              raw = params[:availability_notification].presence || params
              raw = raw.permit(:email, :variant_id, :sku, options: {}, variant: [:sku, { options: {} }])
              variant = raw.delete(:variant) || {}
              raw[:sku] ||= variant[:sku]
              raw[:options] ||= variant[:options]
              raw
            end
          end

          def capture_exception(error)
            return unless defined?(Sentry)

            Sentry.capture_exception(error,
                                     level: 'error',
                                     tags: { component: 'availability_notification', category: 'create_notification' },
                                     extra: { message: error.message })
          end
        end
      end
    end
  end
end
