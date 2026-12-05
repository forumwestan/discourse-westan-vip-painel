# frozen_string_literal: true

require "rails_helper"
require_relative "../support/livepix_helpers"

RSpec.describe Jobs::WestanVipPainelLivepixSync do
  fab!(:group) { Fabricate(:group, name: "vip_elegivel") }
  fab!(:user)

  before { configure_livepix!(group: group) }

  it "removes expired members and closes abandoned checkouts even if the API is down" do
    stub_request(:get, %r{api\.livepix\.gg/v2/subscriptions}).to_return(status: 503)
    group.add(user)
    expired =
      WestanVipPainel::LivepixSubscription.create!(
        user: user, username: user.username, plano: "mensal", reference: "r1", status: "active",
        livepix_subscription_id: "sub-1", granted: true, remove_membership_on_expiry: true,
        access_until: 1.hour.ago,
      )
    abandoned = pending_checkout(user, reference: "r2", created_at: 4.days.ago)

    described_class.new.execute({})

    expect(expired.reload).to have_attributes(status: "expired", granted: false)
    expect(abandoned.reload.status).to eq("abandoned")
    expect(group.reload.users).not_to include(user)
  end

  it "does nothing while the plugin is disabled" do
    SiteSetting.westan_vip_painel_livepix_enabled = false
    record =
      WestanVipPainel::LivepixSubscription.create!(
        user: user, username: user.username, plano: "mensal", reference: "r1", status: "active",
        granted: true, access_until: 1.hour.ago,
      )
    described_class.new.execute({})
    expect(record.reload.granted).to eq(true)
  end
end
