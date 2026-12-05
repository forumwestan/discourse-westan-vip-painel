# frozen_string_literal: true

require "rails_helper"
require_relative "../support/livepix_helpers"

RSpec.describe "LivePix webhooks" do
  fab!(:group) { Fabricate(:group, name: "vip_elegivel") }
  fab!(:user)

  let(:token) { SiteSetting.westan_vip_painel_livepix_webhook_token }
  let(:payload) do
    {
      userId: "owner",
      clientId: "client-123",
      event: "new",
      resource: { id: "sub-1", reference: "ref-1", type: "subscription" },
    }
  end

  before { configure_livepix!(group: group) }

  def deliver(body, path_token: token)
    post "/westan/vip-painel/livepix/webhooks/#{path_token}", params: body.to_json, headers: { "CONTENT_TYPE" => "application/json" }
  end

  it "is off while the LivePix integration is disabled" do
    SiteSetting.westan_vip_painel_livepix_enabled = false
    deliver(payload)
    expect(response.status).to eq(404)
  end

  it "rejects a wrong token without touching anything" do
    expect_not_enqueued_with(job: :westan_vip_painel_livepix_process_webhook) { deliver(payload, path_token: "x" * 48) }
    expect(response.status).to eq(404)
  end

  it "rejects every call while no token is configured" do
    SiteSetting.westan_vip_painel_livepix_webhook_token = ""
    deliver(payload, path_token: "")
    expect(response.status).to eq(404)
  end

  it "ignores webhooks for another LivePix application" do
    expect_not_enqueued_with(job: :westan_vip_painel_livepix_process_webhook) do
      deliver(payload.merge(clientId: "someone-else"))
    end
    expect(response.status).to eq(200)
  end

  it "rejects a body that is not JSON" do
    post "/westan/vip-painel/livepix/webhooks/#{token}", params: "not json", headers: { "CONTENT_TYPE" => "application/json" }
    expect(response.status).to eq(400)
  end

  it "queues subscription events" do
    expect_enqueued_with(
      job: :westan_vip_painel_livepix_process_webhook,
      args: { event: "new", subscription_id: "sub-1", reference: "ref-1" },
    ) { deliver(payload) }
    expect(response.status).to eq(200)
  end

  it "adds the payer to the VIP group once the API confirms the subscription" do
    record = pending_checkout(user, reference: "ref-1")
    stub_remote_subscription(remote_subscription(id: "sub-1", subscriber: user.username))

    Jobs.run_immediately!
    deliver(payload)

    expect(response.status).to eq(200)
    expect(group.reload.users).to include(user)
    expect(record.reload).to have_attributes(status: "active", granted: true, livepix_subscription_id: "sub-1")
  end

  it "does not trust the body: nothing happens if the API says the subscription is still pending" do
    pending_checkout(user, reference: "ref-1")
    stub_remote_subscription(remote_subscription(id: "sub-1", subscriber: user.username, status: "pending"))

    Jobs.run_immediately!
    deliver(payload)

    expect(group.reload.users).not_to include(user)
  end
end
