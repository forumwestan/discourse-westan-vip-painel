# frozen_string_literal: true

require "rails_helper"
require_relative "../support/livepix_helpers"

RSpec.describe "LivePix checkout" do
  fab!(:group) { Fabricate(:group, name: "vip_elegivel") }
  fab!(:user)

  before { configure_livepix!(group: group) }

  it "sends visitors to the login page first" do
    get "/westan/vip-painel/livepix/assinar/mensal"
    expect(response).to redirect_to("/login")
  end

  it "creates the subscription in LivePix with the member's username and email" do
    create =
      stub_request(:post, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/subscriptions").with(
        body: hash_including(
          "planId" => "plan-1",
          "recurrence" => "yearly",
          "subscriber" => { "username" => user.username, "email" => user.email },
          "redirectUrl" => "#{Discourse.base_url}/westan/vip-painel/livepix/retorno",
        ),
      ).to_return(
        status: 201,
        body: { data: { reference: "ref-xyz", redirectUrl: "https://livepix.gg/checkout/ref-xyz" } }.to_json,
        headers: { "Content-Type" => "application/json" },
      )

    sign_in(user)
    get "/westan/vip-painel/livepix/assinar/anual"

    expect(create).to have_been_requested
    expect(response).to redirect_to("https://livepix.gg/checkout/ref-xyz")
    expect(WestanVipPainel::LivepixSubscription.last).to have_attributes(
      user_id: user.id,
      reference: "ref-xyz",
      plano: "anual",
      status: "pending",
      granted: false,
    )
  end

  it "uses a per-period plan when configured" do
    SiteSetting.westan_vip_painel_livepix_plan_overrides = "anual=plan-anual"
    create =
      stub_request(:post, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/subscriptions").with(
        body: hash_including("planId" => "plan-anual"),
      ).to_return(status: 201, body: { data: { reference: "r", redirectUrl: "https://livepix.gg/x" } }.to_json)

    sign_in(user)
    get "/westan/vip-painel/livepix/assinar/anual"
    expect(create).to have_been_requested
  end

  it "returns to the shop with an error when LivePix fails" do
    stub_request(:post, "#{WestanVipPainelLivepixSpecHelpers::API}/v2/subscriptions").to_return(status: 500)
    sign_in(user)
    get "/westan/vip-painel/livepix/assinar/mensal"
    expect(response).to redirect_to("/shop?livepix=erro")
    expect(WestanVipPainel::LivepixSubscription.count).to eq(0)
  end

  it "rejects unknown periods" do
    sign_in(user)
    get "/westan/vip-painel/livepix/assinar/vitalicio"
    expect(response.status).to eq(404)
  end

  it "links the payment on return even before the webhook arrives" do
    record = pending_checkout(user)
    stub_active_list([remote_subscription(id: "sub-9", subscriber: user.username)])

    sign_in(user)
    get "/westan/vip-painel/livepix/retorno"

    expect(response).to redirect_to("/vip-painel?livepix=ok")
    expect(record.reload).to have_attributes(livepix_subscription_id: "sub-9", granted: true)
    expect(group.reload.users).to include(user)
  end

  it "says the payment is pending when LivePix has not confirmed it yet" do
    pending_checkout(user)
    stub_active_list([])

    sign_in(user)
    get "/westan/vip-painel/livepix/retorno"
    expect(response).to redirect_to("/shop?livepix=pendente")
  end
end
