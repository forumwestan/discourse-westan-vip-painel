# frozen_string_literal: true

require "rails_helper"
require_relative "../support/livepix_helpers"

RSpec.describe WestanVipPainel::LivepixAccess do
  let(:now) { Time.zone.parse("2026-12-05 12:00") }
  let(:renew) { Time.zone.parse("2027-01-05 12:00") }

  it "gives access until renewal plus grace when active" do
    expect(described_class.access_until(status: "active", renew_at: renew, previous: nil, grace_days: 3, now: now)).to eq_time(renew + 3.days)
  end

  it "keeps a cancelled subscription until the paid period ends, without grace" do
    expect(described_class.access_until(status: "cancelled", renew_at: renew, previous: renew + 3.days, grace_days: 3, now: now)).to eq_time(renew)
  end

  it "removes a cancelled subscription immediately when configured" do
    expect(described_class.access_until(status: "cancelled", renew_at: renew, previous: nil, grace_days: 3, now: now, cancel_immediately: true)).to eq_time(now)
  end

  it "does not grant anything while the first payment is pending" do
    expect(described_class.access_until(status: "pending", renew_at: renew, previous: nil, grace_days: 3, now: now)).to be_nil
  end

  it "reads the status in any case, including the American spelling" do
    expect(described_class.access_until(status: "Active", renew_at: renew, previous: nil, grace_days: 3, now: now)).to eq_time(renew + 3.days)
    expect(described_class.local_status("Active", "pending")).to eq("active")
    expect(described_class.local_status("Canceled", "active")).to eq("cancelled")
    expect(described_class.local_status("Pending", "pending")).to eq("pending")
  end

  it "picks the plan per period, falling back to the default plan" do
    expect(described_class.plan_id_for("anual", default: "p1", overrides: ["anual=p9"])).to eq("p9")
    expect(described_class.plan_id_for("mensal", default: "p1", overrides: ["anual=p9"])).to eq("p1")
    expect(described_class.plan_id_for("mensal", default: "", overrides: [])).to be_nil
  end
end
