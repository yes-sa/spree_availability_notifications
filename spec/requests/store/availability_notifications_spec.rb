# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Store API v3 availability notifications', type: :request do
  include_context 'API v3 Store guest'

  let(:notification_class) { SpreeAvailabilityNotifications::AvailabilityNotification }

  describe 'POST /api/v3/store/availability_notifications' do
    subject(:create_request) { post '/api/v3/store/availability_notifications', params: params, headers: headers, as: :json }

    let(:email) { 'customer@example.com' }
    let(:size_option) do
      create(:option_value, name: 'M', label: 'M', option_type: create(:option_type, name: 'size', label: 'Size'))
    end
    let(:color_option) do
      create(:option_value, name: 'Black', label: 'Black', option_type: create(:option_type, name: 'color', label: 'Color'))
    end
    let(:variant) { create(:variant, sku: 'SKU-123', option_values: [size_option, color_option]) }
    let(:variant_options) { { 'size' => 'M', 'color' => 'Black' } }
    let(:params) { { email: email, sku: variant.sku, options: variant_options } }

    context 'for a guest, naming the variant by SKU and options' do
      it 'creates the notification and returns no content' do
        expect { create_request }.to change(notification_class, :count).by(1)

        expect(response).to have_http_status(:no_content)
        notification = notification_class.last
        expect(notification).to have_attributes(receiver_email: email, variant: variant, variant_options: variant_options, synced_at: nil)
      end
    end

    context 'with the Spree 5 wrapped body' do
      let(:params) { { availability_notification: { email: email, variant: { sku: variant.sku, options: variant_options } } } }

      it 'creates the notification' do
        expect { create_request }.to change(notification_class, :count).by(1)

        expect(response).to have_http_status(:no_content)
        expect(notification_class.last.variant_options).to eq(variant_options)
      end
    end

    context 'when the variant is named by its prefixed id' do
      let(:params) { { email: email, variant_id: variant.prefixed_id } }

      it 'stores the option values of the variant' do
        expect { create_request }.to change(notification_class, :count).by(1)

        # Spree 6 normalises option value names (lowercase), so those are what is stored.
        expect(notification_class.last).to have_attributes(variant: variant, variant_options: { 'size' => 'm', 'color' => 'black' })
      end
    end

    context 'when variant options are missing' do
      let(:params) { { email: email, sku: variant.sku } }

      it 'stores empty variant options' do
        create_request

        expect(response).to have_http_status(:no_content)
        expect(notification_class.last.variant_options).to eq({})
      end
    end

    context 'for a signed-in customer without an e-mail in the body' do
      include_context 'API v3 Store authenticated'

      let(:params) { { sku: variant.sku, options: variant_options } }

      it "uses the customer's address" do
        expect { create_request }.to change(notification_class, :count).by(1)

        expect(notification_class.last.receiver_email).to eq(user.email)
      end
    end

    context 'when the variant does not exist' do
      let(:params) { { email: email, sku: 'MISSING-SKU', options: variant_options } }

      it 'returns variant_not_found and creates nothing' do
        expect { create_request }.not_to change(notification_class, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response[:error]).to include(
          code: 'variant_not_found',
          message: I18n.t('spree.availability_notifications.errors.variant_not_found', sku: 'MISSING-SKU')
        )
      end
    end

    context 'when the SKU is missing' do
      let(:params) { { email: email, options: variant_options } }

      it 'returns variant_not_found' do
        create_request

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response[:error][:code]).to eq('variant_not_found')
      end
    end

    context 'when the e-mail is invalid' do
      let(:email) { 'invalid-email' }

      it 'returns a validation error' do
        expect { create_request }.not_to change(notification_class, :count)

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body.downcase).to include('is not a valid email address')
      end
    end

    context 'when the e-mail is missing' do
      let(:params) { { sku: variant.sku, options: variant_options } }

      it 'returns a validation error' do
        create_request

        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("can't be blank")
      end
    end

    context 'without a publishable API key' do
      let(:headers) { {} }

      it 'is rejected' do
        expect { create_request }.not_to change(notification_class, :count)

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
