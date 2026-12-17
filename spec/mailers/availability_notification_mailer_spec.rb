# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Spree::AvailabilityNotificationMailer do
  let(:store) { Spree::Store.find_by(default: true) }
  let(:market) { store.default_market }
  let(:product) { create(:product, name: 'Pierścionek Aurora', slug: 'pierscionek-aurora') }
  let(:variant) { create(:variant, product: product) }
  subject(:mail) { described_class.back_in_stock_email(notification) }

  let(:notification) do
    create(:availability_notification, variant: variant, receiver_email: 'jane@example.com', variant_options: { 'Rozmiar' => '16' })
  end

  it 'is addressed to the subscriber from the store address' do
    expect(mail.to).to eq(['jane@example.com'])
    expect(mail.from).to eq([store.mail_from_address])
  end

  it 'names the product in the subject' do
    expect(mail.subject).to eq('Pierścionek Aurora is available again')
  end

  it 'links to the storefront product URL (/products/:slug) and lists the chosen options' do
    body = email_body(mail)

    expect(body).to include("#{store.storefront_url.chomp('/')}/products/pierscionek-aurora")
    expect(body).to include('Rozmiar')
    expect(body).to include('16')
  end

  it 'renders in the store locale' do
    market.update_column(:default_locale, 'pl')
    pl_mail = described_class.back_in_stock_email(notification)

    expect(pl_mail.subject).to eq('Pierścionek Aurora jest ponownie dostępny')
    expect(email_body(pl_mail)).to include('Zobacz produkt')
  ensure
    market.update_column(:default_locale, 'en')
  end
end
