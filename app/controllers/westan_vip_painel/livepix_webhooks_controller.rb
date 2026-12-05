# frozen_string_literal: true

module WestanVipPainel
  # O LivePix não assina os webhooks. A proteção é:
  # 1) token secreto na URL, comparado em tempo constante;
  # 2) clientId do corpo igual ao da nossa aplicação;
  # 3) o corpo só diz "olhe a assinatura X": o estado real é sempre lido na API com nossas credenciais.
  class LivepixWebhooksController < ::ApplicationController
    requires_plugin WestanVipPainel::PLUGIN_NAME

    skip_before_action :verify_authenticity_token, raise: false
    skip_before_action :check_xhr, raise: false
    skip_before_action :redirect_to_login_if_required, raise: false
    skip_before_action :redirect_to_profile_if_required, raise: false
    skip_before_action :preload_json, raise: false
    before_action :ensure_livepix_enabled

    def receive
      expected = SiteSetting.westan_vip_painel_livepix_webhook_token.to_s
      token = params[:token].to_s
      unless expected.present? && token.bytesize == expected.bytesize &&
               ActiveSupport::SecurityUtils.secure_compare(token, expected)
        raise Discourse::NotFound
      end

      payload = parse_payload
      return render(json: { ok: false, error: "invalid_payload" }, status: 400) unless payload

      client_id = payload["clientId"].to_s
      if client_id.present? && client_id != SiteSetting.westan_vip_painel_livepix_client_id.to_s.strip
        Rails.logger.warn("[westan-vip-painel livepix] webhook de outro clientId ignorado")
        return render(json: { ok: true, ignored: "client" })
      end

      resource = payload["resource"].is_a?(Hash) ? payload["resource"] : {}
      if resource["type"] == "subscription" && resource["id"].present?
        Jobs.enqueue(
          :westan_vip_painel_livepix_process_webhook,
          event: payload["event"].to_s.first(40),
          subscription_id: resource["id"].to_s.first(100),
          reference: resource["reference"].to_s.first(200),
        )
        render json: { ok: true }
      else
        render json: { ok: true, ignored: resource["type"].to_s.first(40) }
      end
    end

    private

    def parse_payload
      raw = request.raw_post.to_s
      return nil if raw.bytesize > 64.kilobytes
      parsed = JSON.parse(raw)
      parsed.is_a?(Hash) ? parsed : nil
    rescue JSON::ParserError
      nil
    end

    def ensure_livepix_enabled
      raise Discourse::NotFound unless SiteSetting.westan_vip_painel_livepix_enabled
    end
  end
end
