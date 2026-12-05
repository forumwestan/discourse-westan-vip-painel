# frozen_string_literal: true

module Jobs
  class WestanVipPainelLivepixProcessWebhook < ::Jobs::Base
    sidekiq_options retry: 5

    def execute(args)
      return unless SiteSetting.westan_vip_painel_livepix_enabled
      return unless ::WestanVipPainel::LivepixClient.configured?

      ::WestanVipPainel::LivepixSync.new.handle_webhook!(
        event: args[:event].to_s,
        subscription_id: args[:subscription_id].to_s,
        reference: args[:reference].to_s,
      )
    end
  end
end
