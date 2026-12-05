# frozen_string_literal: true

module WestanVipPainel
  # Cria a assinatura no LivePix em nome do membro logado e guarda a referência,
  # para saber de quem é o pagamento quando o webhook chegar.
  class LivepixCheckout
    class Unavailable < StandardError; end

    def self.start!(user:, plano:, client: LivepixClient.new)
      recurrence = LIVEPIX_RECURRENCES.fetch(plano) { raise Discourse::InvalidParameters.new(:plano) }
      plan_id =
        LivepixAccess.plan_id_for(
          plano,
          default: SiteSetting.westan_vip_painel_livepix_plan_id,
          overrides: SiteSetting.westan_vip_painel_livepix_plan_overrides.to_s.split("|"),
        )
      raise Unavailable, "LivePix: nenhum plano configurado" if plan_id.blank?
      email = user.email
      raise Unavailable, "Conta sem e-mail" if email.blank?

      data =
        client.create_subscription(
          plan_id: plan_id,
          recurrence: recurrence,
          username: user.username,
          email: email,
          redirect_url: "#{Discourse.base_url}/westan/vip-painel/livepix/retorno",
        )
      reference = data && data["reference"].presence
      redirect_url = data && data["redirectUrl"].presence
      raise Unavailable, "LivePix não devolveu o link de pagamento" unless reference && redirect_url

      LivepixSubscription.create!(
        user: user,
        username: user.username,
        plano: plano,
        plan_id: plan_id,
        reference: reference,
        status: "pending",
      )
      redirect_url
    end
  end
end
