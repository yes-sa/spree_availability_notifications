FactoryBot.define do
  factory :availability_notification, class: 'SpreeAvailabilityNotifications::AvailabilityNotification' do
    sequence(:receiver_email) { |n| "subscriber#{n}@example.com" }
    variant { create(:variant) }
    variant_options { {} }
  end
end
