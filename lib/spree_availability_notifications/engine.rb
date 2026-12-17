module SpreeAvailabilityNotifications
  class Engine < Rails::Engine
    require 'spree/core'
    isolate_namespace Spree
    engine_name 'spree_availability_notifications'

    config.generators do |g|
      g.test_framework :rspec
    end

    initializer 'spree_availability_notifications.environment', before: :load_config_initializers do |_app|
      SpreeAvailabilityNotifications::Config = SpreeAvailabilityNotifications::Configuration.new
    end

    # Admin API / dashboard permission: `read_availability_notifications` and
    # `write_availability_notifications` become grantable to roles and API keys.
    initializer 'spree_availability_notifications.permissions' do
      Spree.permissions.register_scope(
        :availability_notifications,
        group: :catalog,
        write: false,
        resources: -> { [SpreeAvailabilityNotifications::AvailabilityNotification] }
      )
    end

    config.to_prepare do
      ::Spree::Variant.prepend(SpreeAvailabilityNotifications::Spree::VariantDecorator) unless
        ::Spree::Variant.included_modules.include?(SpreeAvailabilityNotifications::Spree::VariantDecorator)

      unless ::Spree::StockLevel.included_modules.include?(SpreeAvailabilityNotifications::StockLevelBackInStock)
        ::Spree::StockLevel.include(SpreeAvailabilityNotifications::StockLevelBackInStock)
      end
    end
  end
end
