# frozen_string_literal: true

require "rails_helper"
require_relative "../support/livepix_helpers"

RSpec.describe WestanVipPainel::LivepixSync do
  fab!(:group) { Fabricate(:group, name: "vip_elegivel") }
  fab!(:user)
  fab!(:other_user, :user)

  before do
    configure_livepix!(group: group)
    freeze_time
  end

  let(:sync) { described_class.new }

  def activate!(record, id: "sub-1", renew_at: 30.days.from_now)
    remote = remote_subscription(id: id, subscriber: record.username, renew_at: renew_at)
    stub_remote_subscription(remote)
    sync.handle_webhook!(event: "new", subscription_id: id, reference: record.reference)
    record.reload
  end

  it "grants access until the renewal date plus the grace days" do
    record = activate!(pending_checkout(user))
    expect(record.access_until).to eq_time(33.days.from_now)
    expect(group.users).to include(user)
  end

  it "extends access when LivePix confirms a renewal" do
    record = activate!(pending_checkout(user))
    activate!(record, renew_at: 60.days.from_now)
    expect(record.access_until).to eq_time(63.days.from_now)
  end

  it "matches by username when the reference is unknown" do
    record = pending_checkout(user)
    stub_remote_subscription(remote_subscription(id: "sub-2", subscriber: user.username.upcase))
    sync.handle_webhook!(event: "new", subscription_id: "sub-2", reference: "other-ref")
    expect(record.reload.livepix_subscription_id).to eq("sub-2")
  end

  it "does not match a subscription created before the member clicked Assinar" do
    pending_checkout(user)
    stub_remote_subscription(remote_subscription(id: "sub-3", subscriber: user.username, created_at: 2.days.ago))
    sync.handle_webhook!(event: "new", subscription_id: "sub-3", reference: "other-ref")
    expect(group.reload.users).not_to include(user)
  end

  it "ignores payments of people who never started a checkout in the forum" do
    stub_remote_subscription(remote_subscription(id: "sub-4", subscriber: other_user.username))
    sync.handle_webhook!(event: "new", subscription_id: "sub-4", reference: "unknown")
    expect(group.reload.users).to be_empty
    expect(WestanVipPainel::LivepixSubscription.count).to eq(0)
  end

  it "keeps a cancelled subscriber until the paid period ends, then removes them" do
    record = activate!(pending_checkout(user), renew_at: 10.days.from_now)
    stub_remote_subscription(remote_subscription(id: "sub-1", subscriber: user.username, status: "cancelled", renew_at: 10.days.from_now))
    sync.handle_webhook!(event: "cancelled", subscription_id: "sub-1")

    expect(record.reload).to have_attributes(status: "cancelled", granted: true)
    expect(record.access_until).to eq_time(10.days.from_now)

    WestanVipPainel::LivepixMembership.expire_due!(now: 11.days.from_now)
    expect(record.reload).to have_attributes(status: "expired", granted: false)
    expect(group.reload.users).not_to include(user)
  end

  it "removes immediately on cancellation when configured" do
    SiteSetting.westan_vip_painel_livepix_cancel_removes_immediately = true
    record = activate!(pending_checkout(user))
    stub_remote_subscription(remote_subscription(id: "sub-1", subscriber: user.username, status: "cancelled"))
    sync.handle_webhook!(event: "cancelled", subscription_id: "sub-1")

    expect(record.reload.granted).to eq(false)
    expect(group.reload.users).not_to include(user)
  end

  it "never removes members that were already in the group before subscribing" do
    group.add(user)
    record = activate!(pending_checkout(user))
    expect(record.remove_membership_on_expiry).to eq(false)

    WestanVipPainel::LivepixMembership.expire_due!(now: 40.days.from_now)
    expect(record.reload.granted).to eq(false)
    expect(group.reload.users).to include(user)
  end

  it "removes on expiry a member an admin added after the checkout started" do
    record = pending_checkout(user, created_at: 1.hour.ago)
    group.add(user)
    activate!(record)
    expect(record.reload.remove_membership_on_expiry).to eq(true)

    WestanVipPainel::LivepixMembership.expire_due!(now: 40.days.from_now)
    expect(group.reload.users).not_to include(user)
  end

  it "keeps the member while another subscription is still paid" do
    first = activate!(pending_checkout(user), id: "sub-a", renew_at: 5.days.from_now)
    second = activate!(pending_checkout(user), id: "sub-b", renew_at: 60.days.from_now)

    WestanVipPainel::LivepixMembership.expire_due!(now: 20.days.from_now)
    expect(first.reload.granted).to eq(false)
    expect(second.reload.granted).to eq(true)
    expect(group.reload.users).to include(user)
  end

  it "catches renewals whose webhook was lost" do
    record = activate!(pending_checkout(user), renew_at: 1.day.from_now)
    stub_remote_subscription(remote_subscription(id: "sub-1", subscriber: user.username, renew_at: 31.days.from_now))
    stub_active_list([])

    sync.sync_all!
    expect(record.reload.access_until).to eq_time(34.days.from_now)
  end

  it "links paid checkouts whose webhook was lost" do
    record = pending_checkout(user)
    stub_active_list([remote_subscription(id: "sub-5", subscriber: user.username)])

    sync.sync_all!
    expect(record.reload).to have_attributes(livepix_subscription_id: "sub-5", status: "active", granted: true)
  end

  it "grants access when LivePix reports the status capitalized" do
    record = pending_checkout(user)
    stub_active_list(
      [
        remote_subscription(id: "sub-6", subscriber: user.username, status: "Active"),
        remote_subscription(id: "sub-7", subscriber: "outro", status: "Pending"),
      ],
    )

    sync.sync_all!
    expect(record.reload).to have_attributes(livepix_subscription_id: "sub-6", status: "active", granted: true)
    expect(GroupUser.exists?(group_id: group.id, user_id: user.id)).to eq(true)
  end

  it "activates a linked subscription that LivePix reports as Active" do
    record = pending_checkout(user)
    record.update!(livepix_subscription_id: "sub-8")
    stub_remote_subscription(remote_subscription(id: "sub-8", subscriber: user.username, status: "Active"))
    stub_active_list([])

    sync.sync_all!
    expect(record.reload).to have_attributes(status: "active", granted: true)
  end
end
