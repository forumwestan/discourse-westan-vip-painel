# frozen_string_literal: true

module WestanVipPainel
  class LivepixCheckoutController < ::ApplicationController
    requires_plugin WestanVipPainel::PLUGIN_NAME

    skip_before_action :check_xhr, raise: false
    skip_before_action :preload_json, raise: false
    before_action :ensure_livepix_enabled

    SHOP_PATH = "/shop"

    # GET /westan/vip-painel/livepix/assinar/:plano — link simples, usável em qualquer botão do tema.
    def start
      unless current_user
        cookies[:destination_url] = request.fullpath
        return redirect_to path("/login")
      end

      RateLimiter.new(current_user, "westan-vip-painel-livepix-checkout", 10, 1.hour).performed!
      url = LivepixCheckout.start!(user: current_user, plano: params[:plano].to_s)
      redirect_to url, allow_other_host: true
    rescue RateLimiter::LimitExceeded
      redirect_to path("#{SHOP_PATH}?livepix=limite")
    rescue LivepixCheckout::Unavailable, LivepixClient::Error => error
      Rails.logger.warn("[westan-vip-painel livepix] checkout falhou para #{current_user&.username}: #{error.message}")
      redirect_to path("#{SHOP_PATH}?livepix=erro")
    end

    # GET /westan/vip-painel/livepix/retorno — o LivePix manda o membro de volta para cá depois do pagamento.
    def back
      return redirect_to(path(SHOP_PATH)) unless current_user

      if LivepixClient.configured? && LivepixSubscription.pending_recent.where(user_id: current_user.id).exists?
        begin
          RateLimiter.new(current_user, "westan-vip-painel-livepix-return", 6, 1.minute).performed!
          LivepixSync.new.reconcile_pending!(user: current_user)
        rescue RateLimiter::LimitExceeded, LivepixClient::Error => error
          Rails.logger.warn("[westan-vip-painel livepix] retorno sem sincronizar: #{error.message}")
        end
      end

      active = LivepixSubscription.granted.where(user_id: current_user.id).where("access_until > ?", Time.zone.now).exists?
      redirect_to path(active ? "/vip-painel?livepix=ok" : "#{SHOP_PATH}?livepix=pendente")
    end

    private

    def ensure_livepix_enabled
      raise Discourse::NotFound unless SiteSetting.westan_vip_painel_livepix_enabled
    end
  end
end
