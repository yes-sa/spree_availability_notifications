# frozen_string_literal: true

module SpreeAvailabilityNotifications
  class CreateAvailabilityNotificationService
    class CreateAvailabilityNotificationServiceError < StandardError; end

    def self.call(...)
      new(...).call
    end

    # @param email [String] the subscriber (a guest's input, or the signed-in customer's address)
    # @param variant_sku [String, nil] variant looked up by SKU (+ options), as on Spree 5
    # @param variant_options [Hash] option type => value, narrows the SKU lookup
    # @param variant_id [String, nil] Spree 6 prefixed id (`variant_...`); wins over the SKU
    def initialize(email:, variant_sku: nil, variant_options: {}, variant_id: nil)
      @email = email
      @variant_sku = variant_sku
      @variant_id = variant_id
      @variant_options = normalize_options(variant_options)
    end

    def call
      AvailabilityNotification.create!(
        receiver_email: email,
        variant: variant,
        variant_options: stored_options
      )
    end

    private

    attr_reader :email, :variant_sku, :variant_options, :variant_id

    def stored_options
      return variant_options if variant_options.present? || variant_id.blank?

      options_of(variant)
    end

    # The variant's own option values (option type name => value name), used
    # when the caller identified the variant by id and sent no options.
    def options_of(variant)
      variant.option_values.includes(:option_type).to_h { |value| [value.option_type.name, value.name] }
    end

    # Options may come straight from the controller as ActionController::Parameters
    def normalize_options(options)
      options = options.to_h if options.respond_to?(:to_h)

      options.presence || {}
    end

    def variant
      @variant = find_variant unless defined?(@variant)

      return @variant if @variant

      raise CreateAvailabilityNotificationServiceError,
            I18n.t(
              'spree.availability_notifications.errors.variant_not_found',
              sku: variant_sku.presence || variant_id
            )
    end

    def find_variant
      return ::Spree::Variant.find_by_prefix_id(variant_id) if variant_id.present?
      return if variant_sku.blank?

      scope = variant_options.reduce(::Spree::Variant.where(sku: variant_sku)) do |variants, (type, value)|
        variants.where(id: variants_with_option(type, value))
      end

      scope.first
    end

    def variants_with_option(type, value)
      ::Spree::Variant
        .joins(option_values: :option_type)
        .where('LOWER(spree_option_types.name) = :type', type: type.to_s.downcase)
        .where(
          'LOWER(spree_option_values.name) = :value ' \
          'OR LOWER(spree_option_values.label) = :value',
          value: value.to_s.downcase
        )
        .select(:id)
    end
  end
end
