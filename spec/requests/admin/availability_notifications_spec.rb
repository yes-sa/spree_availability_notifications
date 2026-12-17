# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Admin API v3 availability notifications', type: :request do
  include_context 'API v3 Admin'

  let(:headers) { api_key_headers }
  let(:variant_a) { create(:variant, sku: 'RING-A') }
  let(:variant_b) { create(:variant, sku: 'RING-B') }

  before do
    create_list(:availability_notification, 2, variant: variant_a, variant_options: { 'size' => '16' })
    create(:availability_notification, variant: variant_a, variant_options: { 'size' => '18' })
    create(:availability_notification, variant: variant_b, created_at: 3.months.ago)
  end

  describe 'GET /api/v3/admin/availability_notifications' do
    subject(:list) { get '/api/v3/admin/availability_notifications', params: params, headers: headers }

    let(:params) { {} }

    it 'groups subscriptions by variant and options with a count' do
      list

      expect(response).to have_http_status(:ok)
      rows = json_response[:data].index_by { |row| [row[:sku], row[:variant_options]] }
      expect(rows[['RING-A', { 'size' => '16' }]]).to include(notifications_count: 2, variant_id: variant_a.prefixed_id)
      expect(rows[['RING-A', { 'size' => '18' }]]).to include(notifications_count: 1)
      expect(rows[['RING-B', {}]]).to include(notifications_count: 1)
      expect(json_response[:meta]).to include(page: 1, count: 3)
    end

    context 'with a date range' do
      let(:params) { { range: 'week' } }

      it 'only counts recent subscriptions' do
        list

        expect(json_response[:data].map { |row| row[:sku] }).not_to include('RING-B')
      end
    end

    context 'with a custom range' do
      let(:params) { { range: 'custom', from: 4.months.ago.to_date.iso8601, to: 2.months.ago.to_date.iso8601 } }

      it 'returns what was subscribed in it' do
        list

        expect(json_response[:data].map { |row| row[:sku] }).to eq(['RING-B'])
      end
    end

    context 'with pagination' do
      let(:params) { { limit: 1, page: 2 } }

      it 'pages the groups' do
        list

        expect(json_response[:data].size).to eq(1)
        expect(json_response[:meta]).to include(page: 2, limit: 1, count: 3, pages: 3)
      end
    end

    context 'with a key without the scope' do
      let(:secret_api_key) { create(:api_key, :secret, store: store, scopes: ['read_orders']) }

      it 'is forbidden' do
        list

        expect(response).to have_http_status(:forbidden)
      end
    end

    context 'with a key holding read_availability_notifications' do
      let(:secret_api_key) { create(:api_key, :secret, store: store, scopes: ['read_availability_notifications']) }

      it 'is allowed' do
        list

        expect(response).to have_http_status(:ok)
      end
    end

    context 'without credentials' do
      let(:headers) { {} }

      it 'is unauthorized' do
        list

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe 'GET /api/v3/admin/availability_notifications/:id' do
    subject(:show) do
      get "/api/v3/admin/availability_notifications/#{variant_a.prefixed_id}",
          params: { variant_options: { size: '16' }.to_json }, headers: headers
    end

    it 'lists the subscribers of one group, newest first' do
      show

      expect(response).to have_http_status(:ok)
      expect(json_response[:variant]).to include(id: variant_a.prefixed_id, sku: 'RING-A', variant_options: { 'size' => '16' })
      expect(json_response[:data].size).to eq(2)
      expect(json_response[:data].first).to include(:receiver_email, :created_at, :synced_at)
    end

    it 'rejects unparsable options' do
      get "/api/v3/admin/availability_notifications/#{variant_a.prefixed_id}", params: { variant_options: '{oops' }, headers: headers

      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'is 404 for an unknown variant' do
      get '/api/v3/admin/availability_notifications/variant_doesnotexist', headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /api/v3/admin/availability_notifications/export' do
    it 'returns every subscription as CSV' do
      get '/api/v3/admin/availability_notifications/export', headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('text/csv')
      rows = ::CSV.parse(response.body, headers: true)
      expect(rows.size).to eq(4)
      expect(rows.headers).to eq(%w[variant_id sku name variant_options receiver_email created_at synced_at])
      expect(rows.map { |row| row['sku'] }).to include('RING-A', 'RING-B')
    end

    it 'honours the date range' do
      get '/api/v3/admin/availability_notifications/export', params: { range: 'week' }, headers: headers

      expect(::CSV.parse(response.body, headers: true).size).to eq(3)
    end
  end

  describe 'staff roles (JWT)' do
    include_context 'API v3 Admin with custom permissions'

    context 'with read_availability_notifications' do
      let(:custom_permissions) { %w[read_availability_notifications] }

      it 'lists the subscriptions' do
        get '/api/v3/admin/availability_notifications', headers: headers

        expect(response).to have_http_status(:ok)
        expect(json_response[:data]).not_to be_empty
      end
    end

    context 'without the permission' do
      let(:custom_permissions) { %w[read_orders] }

      it 'is forbidden' do
        get '/api/v3/admin/availability_notifications', headers: headers

        expect(response).to have_http_status(:forbidden)
        expect(json_response[:error][:details]).to include(required_permission: 'read_availability_notifications')
      end
    end
  end
end
