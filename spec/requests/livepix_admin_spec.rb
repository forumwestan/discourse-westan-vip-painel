# frozen_string_literal: true

require "rails_helper"
require_relative "../support/livepix_helpers"

RSpec.describe "LivePix admin" do
  fab!(:group) { Fabricate(:group, name: "vip_elegivel") }
  fab!(:admin)
  fab!(:moderator)

  before do
    configure_livepix!(group: group)
    stub_request(:get, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/subscriptions/plans").with(query: hash_including({})).to_return(
      status: 200,
      body: { data: [{ id: "plan-1", slug: "premium", name: "Premium", amount: 700, currency: "BRL" }] }.to_json,
    )
    stub_request(:get, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/webhooks").to_return(status: 200, body: { data: [] }.to_json)
  end

  it "is admin only" do
    sign_in(moderator)
    get "/westan/vip-painel/livepix/admin/status.json"
    expect(response.status).to eq(404).or eq(403)
  end

  it "generates the webhook token and shows plans" do
    SiteSetting.westan_vip_painel_livepix_webhook_token = ""
    sign_in(admin)
    get "/westan/vip-painel/livepix/admin/status.json"

    expect(response.status).to eq(200)
    token = SiteSetting.westan_vip_painel_livepix_webhook_token
    expect(token.length).to eq(48)
    expect(response.parsed_body["webhook_url"]).to eq("#{Discourse.base_url}/westan/vip-painel/livepix/webhooks/#{token}")
    expect(response.parsed_body["plans"].first["id"]).to eq("plan-1")
    expect(response.parsed_body["webhook_registered"]).to eq(false)
    expect(response.body).not_to include("secret-456")
  end

  it "still reports the webhook when listing plans fails" do
    stub_request(:get, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/subscriptions/plans").with(query: hash_including({})).to_return(
      status: 429,
      headers: { "X-RateLimit-Limit" => "10", "X-RateLimit-Remaining" => "0" },
    )
    url = "#{Discourse.base_url}/westan/vip-painel/livepix/webhooks/#{SiteSetting.westan_vip_painel_livepix_webhook_token}"
    stub_request(:get, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/webhooks").to_return(
      status: 200,
      body: { data: [{ id: "wh-1", url: url }] }.to_json,
    )
    sign_in(admin)
    get "/westan/vip-painel/livepix/admin/status.json"

    expect(response.status).to eq(200)
    expect(response.parsed_body["webhook_registered"]).to eq(true)
    expect(response.parsed_body["api_ok"]).to eq(false)
    expect(response.parsed_body["plans_error"]).to include("429", "restantes 0")
  end

  it "registers the webhook in LivePix" do
    create =
      stub_request(:post, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/webhooks").with(
        body: { url: "#{Discourse.base_url}/westan/vip-painel/livepix/webhooks/#{SiteSetting.westan_vip_painel_livepix_webhook_token}" }.to_json,
      ).to_return(status: 201, body: { data: { id: "wh-1" } }.to_json)

    sign_in(admin)
    post "/westan/vip-painel/livepix/admin/webhook.json"
    expect(response.status).to eq(200)
    expect(create).to have_been_requested
  end
end
