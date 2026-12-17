# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SpreeAvailabilityNotifications::NotifyJob do
  let(:variant) { create(:variant) }
  let!(:first) { create(:availability_notification, variant: variant, receiver_email: 'first@example.com') }
  let!(:second) { create(:availability_notification, variant: variant, receiver_email: 'second@example.com') }
  let!(:other_variant_notification) { create(:availability_notification) }

  before { ActionMailer::Base.deliveries.clear }

  it 'mails every waiting subscriber of the variant and stamps synced_at' do
    described_class.perform_now(variant.id)

    expect(ActionMailer::Base.deliveries.flat_map(&:to)).to contain_exactly('first@example.com', 'second@example.com')
    expect(first.reload.synced_at).to be_present
    expect(second.reload.synced_at).to be_present
    expect(other_variant_notification.reload.synced_at).to be_nil
  end

  it 'does not mail the same subscriber twice' do
    described_class.perform_now(variant.id)
    expect { described_class.perform_now(variant.id) }.not_to(change { ActionMailer::Base.deliveries.size })
  end

  it 'ignores a variant that no longer exists' do
    expect { described_class.perform_now(0) }.not_to raise_error
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it 'leaves a failed delivery unstamped, continues with the rest and raises for the retry' do
    allow(Rails.error).to receive(:report)
    calls = 0
    allow(Spree::AvailabilityNotificationMailer).to receive(:back_in_stock_email).and_wrap_original do |original, notification|
      calls += 1
      raise 'smtp down' if calls == 1

      original.call(notification)
    end

    expect { described_class.new.perform(variant.id) }.to raise_error('smtp down')

    expect(first.reload.synced_at).to be_nil
    expect(second.reload.synced_at).to be_present
    expect(ActionMailer::Base.deliveries.flat_map(&:to)).to eq(['second@example.com'])
  end
end
