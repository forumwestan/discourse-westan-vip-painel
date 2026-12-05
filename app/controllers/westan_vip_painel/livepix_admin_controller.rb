# frozen_string_literal: true

module WestanVipPainel
  class LivepixAdminController < ::ApplicationController
    requires_plugin WestanVipPainel::PLUGIN_NAME
    before_action :ensure_admin

    def status
      ensure_webhook_token!
      payload = {
        enabled: SiteSetting.westan_vip_painel_livepix_enabled,
        configured: LivepixClient.configured?,
        webhook_url: webhook_url,
        group: SiteSetting.westan_vip_painel_premium_group,
        plan_id: SiteSetting.westan_vip_painel_livepix_plan_id,
        checkout_urls: LIVEPIX_RECURRENCES.keys.index_with { |plano| "#{Discourse.base_url}/westan/vip-painel/livepix/assinar/#{plano}" },
        subscriptions:
          LivepixSubscription.includes(:user).order(updated_at: :desc).limit(50).map(&:as_admin_json),
      }

      if LivepixClient.configured?
        begin
          client = LivepixClient.new
          payload[:plans] = client.plans.map { |plan| plan.slice("id", "slug", "name", "amount", "currency") }
          payload[:webhooks] = client.webhooks.map { |hook| hook.slice("id", "url", "createdAt") }
          payload[:webhook_registered] = payload[:webhooks].any? { |hook| hook["url"] == webhook_url }
          payload[:api_ok] = true
        rescue LivepixClient::Error => error
          payload[:api_ok] = false
          payload[:api_error] = error.message
        end
      end

      render json: payload
    end

    def register_webhook
      ensure_webhook_token!
      client = LivepixClient.new
      unless client.webhooks.any? { |hook| hook["url"] == webhook_url }
        client.create_webhook(webhook_url)
      end
      render json: { ok: true, webhook_url: webhook_url }
    rescue LivepixClient::Error => error
      render json: { ok: false, error: error.message }, status: 422
    end

    def sync
      Jobs.enqueue(:westan_vip_painel_livepix_sync)
      render json: { ok: true }
    end

    private

    def ensure_webhook_token!
      return if SiteSetting.westan_vip_painel_livepix_webhook_token.present?
      SiteSetting.westan_vip_painel_livepix_webhook_token = SecureRandom.hex(24)
    end

    def webhook_url
      "#{Discourse.base_url}/westan/vip-painel/livepix/webhooks/#{SiteSetting.westan_vip_painel_livepix_webhook_token}"
    end
  end
end
