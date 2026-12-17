# frozen_string_literal: true

require 'csv'

module Spree
  module Api
    module V3
      module Admin
        # Read-only Admin API for the "notify me" subscriptions: the list grouped
        # by variant and options (what the Spree 5 admin page showed), the
        # subscribers of one group, and a CSV export. Meant for a future
        # spree_dashboard plugin; guarded by the `availability_notifications`
        # permission scope.
        class AvailabilityNotificationsController < Admin::BaseController
          scoped_resource :availability_notifications

          DEFAULT_LIMIT = 25
          MAX_LIMIT = 100
          RANGES = { 'day' => 1.day, 'week' => 1.week, 'month' => 1.month }.freeze

          # GET /api/v3/admin/availability_notifications?range=day|week|month|custom|all&from=&to=&page=&limit=
          def index
            groups = grouped_scope
            total = groups.except(:select, :order).count.size
            rows = groups.limit(limit).offset((page - 1) * limit).to_a

            render json: {
              data: rows.map { |row| serialize_group(row) },
              meta: { page: page, limit: limit, count: total, pages: (total.to_f / limit).ceil }
            }
          end

          # GET /api/v3/admin/availability_notifications/:variant_id?variant_options={"size":"16"}
          def show
            variant = store_variants.find_by_prefix_id!(params[:id])
            options = parse_options
            return render_error(code: ERROR_CODES[:parameter_invalid], message: 'Invalid variant options', status: :unprocessable_content) if options.nil?

            notifications = dated_scope.where(variant_id: variant.id, variant_options: options).order(created_at: :desc)

            render json: {
              variant: serialize_variant(variant, options),
              data: notifications.map { |notification| serialize_notification(notification) }
            }
          end

          # GET /api/v3/admin/availability_notifications/export(.csv)?range=...
          def export
            csv = ::CSV.generate do |out|
              out << %w[variant_id sku name variant_options receiver_email created_at synced_at]
              dated_scope.joins(:variant).where(variant_id: store_variants.select(:id)).includes(variant: :product)
                         .order(:created_at).find_each do |notification|
                variant = notification.variant
                out << [variant.prefixed_id, variant.sku, variant.name, notification.variant_options.to_json,
                        notification.receiver_email, notification.created_at.iso8601, notification.synced_at&.iso8601]
              end
            end

            send_data csv, type: 'text/csv', filename: 'availability_notifications.csv'
          end

          private

          def store_variants
            ::Spree::Variant.joins(:product).where(spree_products: { store_id: current_store.id })
          end

          def grouped_scope
            table = ::SpreeAvailabilityNotifications::AvailabilityNotification.table_name
            dated_scope
              .joins(:variant)
              .where(variant_id: store_variants.select(:id))
              .select(
                :variant_id,
                :variant_options,
                'spree_variants.sku AS variant_sku',
                'COUNT(*) AS notifications_count',
                "MAX(#{table}.created_at) AS last_created_at"
              )
              .group(:variant_id, :variant_options, 'spree_variants.sku')
              .order(Arel.sql('last_created_at DESC, variant_id'))
          end

          def dated_scope
            scope = ::SpreeAvailabilityNotifications::AvailabilityNotification.all
            from, to = date_range
            from && to ? scope.where(created_at: from..to) : scope
          end

          def date_range
            range = params[:range].to_s
            if RANGES.key?(range)
              [RANGES[range].ago.beginning_of_day, Time.current.end_of_day]
            elsif range == 'custom'
              from = parse_date(params[:from]) || Time.zone.today.beginning_of_day
              to = parse_date(params[:to]) || from
              [from.beginning_of_day, to.end_of_day]
            else
              [nil, nil]
            end
          end

          def parse_date(value)
            return if value.blank?

            Time.zone.parse(value.to_s)
          rescue ArgumentError, TypeError
            nil
          end

          # The group's options as stored ({} when none). nil when unparsable.
          def parse_options
            raw = params[:variant_options]
            return {} if raw.blank?

            parsed = raw.is_a?(String) ? JSON.parse(raw) : raw.to_unsafe_h
            parsed.is_a?(Hash) ? parsed : nil
          rescue JSON::ParserError
            nil
          end

          def page
            [params[:page].to_i, 1].max
          end

          def limit
            requested = params[:limit].to_i
            requested.positive? ? [requested, MAX_LIMIT].min : DEFAULT_LIMIT
          end

          def serialize_group(row)
            {
              variant_id: ::Spree::Variant.prefixed_id_for(row.variant_id),
              sku: row.variant_sku,
              variant_options: row.variant_options,
              notifications_count: row.notifications_count.to_i,
              last_created_at: row.last_created_at
            }
          end

          def serialize_variant(variant, options)
            { id: variant.prefixed_id, sku: variant.sku, name: variant.name, variant_options: options }
          end

          def serialize_notification(notification)
            {
              id: notification.id,
              receiver_email: notification.receiver_email,
              synced_at: notification.synced_at,
              created_at: notification.created_at
            }
          end
        end
      end
    end
  end
end
