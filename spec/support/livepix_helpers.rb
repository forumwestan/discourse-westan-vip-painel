# frozen_string_literal: true

module WestanVipPainelLivepixSpecHelpers
  API = "https://api.livepix.gg"

  def configure_livepix!(group:)
    SiteSetting.westan_vip_painel_livepix_enabled = true
    SiteSetting.westan_vip_painel_livepix_client_id = "client-123"
    SiteSetting.westan_vip_painel_livepix_client_secret = "secret-456"
    SiteSetting.westan_vip_painel_livepix_webhook_token = "tok" * 16
    SiteSetting.westan_vip_painel_livepix_plan_id = "plan-1"
    SiteSetting.westan_vip_painel_premium_group = group.name
    SiteSetting.westan_vip_painel_livepix_grace_days = 3
    Discourse.redis.keys("westan_vip_painel_livepix_token:*").each { |key| Discourse.redis.del(key) }
    stub_request(:post, "https://oauth.livepix.gg/oauth2/token").to_return(
      status: 200,
      body: { access_token: "access-token", expires_in: 3600 }.to_json,
      headers: { "Content-Type" => "application/json" },
    )
  end

  def remote_subscription(id:, subscriber:, status: "active", renew_at: 30.days.from_now, created_at: Time.zone.now)
    {
      "id" => id,
      "subscriber" => subscriber,
      "months" => 1,
      "currency" => "BRL",
      "amount" => 700,
      "recurrence" => "monthly",
      "status" => status,
      "renewAt" => renew_at&.iso8601,
      "updatedAt" => Time.zone.now.iso8601,
      "createdAt" => created_at.iso8601,
    }
  end

  def stub_remote_subscription(data)
    stub_request(:get, "#{API}/v2/subscriptions/#{data["id"]}").with(
      headers: { "Authorization" => "Bearer access-token" },
    ).to_return(status: 200, body: { data: data }.to_json, headers: { "Content-Type" => "application/json" })
  end

  def stub_active_list(items)
    stub_request(:get, "#{API}/v2/subscriptions").with(query: hash_including("status" => "active")).to_return(
      status: 200,
      body: { data: items }.to_json,
      headers: { "Content-Type" => "application/json" },
    )
  end

  def pending_checkout(user, reference: "ref-#{SecureRandom.hex(4)}", plano: "mensal", created_at: Time.zone.now)
    WestanVipPainel::LivepixSubscription.create!(
      user: user,
      username: user.username,
      plano: plano,
      plan_id: "plan-1",
      reference: reference,
      status: "pending",
      created_at: created_at,
    )
  end
end

RSpec.configure { |config| config.include WestanVipPainelLivepixSpecHelpers }
