# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SpreeAvailabilityNotifications::StockLevelBackInStock do
  let(:stock_location) { create(:stock_location) }
  let(:variant) { create(:variant, create_stock: false) }
  let!(:stock_level) { create(:stock_level, variant: variant, stock_location: stock_location, adjust_count_on_hand: false) }
  let!(:notification) { create(:availability_notification, variant: variant) }
  let(:dispatched) { [] }

  before do
    stub_const('Dispatched', dispatched)
    SpreeAvailabilityNotifications::Config.dispatcher = ->(variant_id) { Dispatched << variant_id }
  end

  after { SpreeAvailabilityNotifications::Config.dispatcher = nil }

  it 'is mixed into Spree::StockLevel (and its Spree::StockItem alias)' do
    expect(Spree::StockItem.included_modules).to include(described_class)
  end

  context 'when a sold-out variant is restocked' do
    it 'dispatches the variant id once' do
      stock_level.adjust_count_on_hand(5)

      expect(dispatched).to eq([variant.id])
    end

    it 'dispatches when the stock level is created already filled' do
      other = create(:variant, create_stock: false)
      create(:availability_notification, variant: other)

      create(:stock_level, variant: other, stock_location: stock_location, adjust_count_on_hand: true)

      expect(dispatched).to include(other.id)
    end
  end

  context 'when the variant already had stock' do
    before { stock_level.adjust_count_on_hand(3) && dispatched.clear }

    it 'does not dispatch for further restocking' do
      stock_level.adjust_count_on_hand(2)

      expect(dispatched).to be_empty
    end
  end

  context 'when stock only decreases' do
    before { stock_level.adjust_count_on_hand(3) && dispatched.clear }

    it 'does not dispatch' do
      stock_level.adjust_count_on_hand(-1)

      expect(dispatched).to be_empty
    end
  end

  context 'when the stock location is inactive' do
    let(:stock_location) { create(:stock_location, active: false) }

    it 'does not dispatch' do
      stock_level.adjust_count_on_hand(5)

      expect(dispatched).to be_empty
    end
  end

  context 'when the variant does not track inventory' do
    before { variant.update_column(:track_inventory, false) }

    it 'does not dispatch' do
      stock_level.adjust_count_on_hand(5)

      expect(dispatched).to be_empty
    end
  end

  context 'when other stock locations already hold units' do
    before do
      other_level = create(:stock_level, variant: variant, stock_location: create(:stock_location), adjust_count_on_hand: false)
      other_level.adjust_count_on_hand(4)
      dispatched.clear
    end

    it 'does not dispatch, the variant never ran out' do
      stock_level.adjust_count_on_hand(5)

      expect(dispatched).to be_empty
    end
  end

  context 'when nobody waits for the variant' do
    before { notification.destroy }

    it 'does not dispatch' do
      stock_level.adjust_count_on_hand(5)

      expect(dispatched).to be_empty
    end
  end

  context 'when every subscriber has already been notified' do
    before { notification.update_column(:synced_at, Time.current) }

    it 'does not dispatch' do
      stock_level.adjust_count_on_hand(5)

      expect(dispatched).to be_empty
    end
  end

  context 'with the default dispatcher' do
    before { SpreeAvailabilityNotifications::Config.dispatcher = nil }

    it 'enqueues NotifyJob' do
      expect { stock_level.adjust_count_on_hand(5) }
        .to have_enqueued_job(SpreeAvailabilityNotifications::NotifyJob).with(variant.id)
    end
  end
end
