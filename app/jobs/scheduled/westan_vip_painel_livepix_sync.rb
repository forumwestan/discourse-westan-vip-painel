# frozen_string_literal: true

module Jobs
  # Rede de segurança: confere as assinaturas na API (caso um webhook se perca)
  # e tira do grupo quem venceu.
  class WestanVipPainelLivepixSync < ::Jobs::Scheduled
    every 1.hour

    def execute(_args)
      return unless SiteSetting.westan_vip_painel_livepix_enabled

      if ::WestanVipPainel::LivepixClient.configured?
        begin
          ::WestanVipPainel::LivepixSync.new.sync_all!
        rescue ::WestanVipPainel::LivepixClient::Error => error
          Rails.logger.warn("[westan-vip-painel livepix] sincronização falhou: #{error.message}")
        end
      end
      ::WestanVipPainel::LivepixSync.close_abandoned!
      ::WestanVipPainel::LivepixMembership.expire_due!
    end
  end
end
