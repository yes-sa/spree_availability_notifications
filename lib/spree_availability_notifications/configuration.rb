module SpreeAvailabilityNotifications
  class Configuration < Spree::Preferences::Configuration
    # Called with the variant id once stock of a variant that had none returns.
    # The default enqueues SpreeAvailabilityNotifications::NotifyJob, which
    # sends the Spree 6 e-mail to every subscriber that has not been notified.
    #
    # A host that delivers the notifications another way (e.g. by publishing to
    # a message queue, as Verona did on Spree 5) replaces it:
    #
    #   SpreeAvailabilityNotifications::Config.dispatcher = ->(variant_id) { SyncNotificationsJob.perform_async(variant_id) }
    attr_writer :dispatcher

    def dispatcher
      @dispatcher ||= ->(variant_id) { SpreeAvailabilityNotifications::NotifyJob.perform_later(variant_id) }
    end
  end
end
