# frozen_string_literal: true

module WestanVipPainel
  # Lê o estado da assinatura na API do LivePix (nunca confia no corpo do webhook)
  # e aplica no fórum: entra, renova ou sai do grupo VIP.
  class LivepixSync
    # Folga entre o clique em "Assinar" e o createdAt da assinatura no LivePix.
    CLOCK_SKEW = 10.minutes

    def initialize(client: LivepixClient.new, now: Time.zone.now)
      @client = client
      @now = now
    end

    def handle_webhook!(event:, subscription_id:, reference: nil)
      return if subscription_id.blank?

      remote = @client.subscription(subscription_id)
      return log("assinatura #{subscription_id} sem dados na API (evento #{event})") unless remote.is_a?(Hash)

      remote_id = (remote["id"].presence || subscription_id).to_s
      record = LivepixSubscription.find_by(livepix_subscription_id: remote_id)
      record ||= LivepixSubscription.find_by(reference: reference.to_s, livepix_subscription_id: nil) if reference.present?
      record ||= match_pending(remote)
      return log("assinatura #{remote_id} (#{remote["subscriber"]}) não corresponde a nenhum checkout do fórum") unless record

      apply!(record, remote)
    rescue LivepixClient::NotFound
      log("assinatura #{subscription_id} não encontrada na API (evento #{event})")
    end

    def apply!(record, remote)
      DistributedMutex.synchronize("westan_vip_painel_livepix_sub_#{record.id}") do
        record.reload
        remote_id = remote["id"].to_s.presence
        if remote_id && record.livepix_subscription_id.blank? &&
             !LivepixSubscription.where(livepix_subscription_id: remote_id).exists?
          record.livepix_subscription_id = remote_id
        end

        renew_at = LivepixAccess.parse_time(remote["renewAt"])
        record.remote_status = remote["status"].to_s
        record.renew_at = renew_at if renew_at
        record.access_until =
          LivepixAccess.access_until(
            status: record.remote_status,
            renew_at: renew_at,
            previous: record.access_until,
            grace_days: SiteSetting.westan_vip_painel_livepix_grace_days,
            now: @now,
            cancel_immediately: SiteSetting.westan_vip_painel_livepix_cancel_removes_immediately,
          )
        record.status = LivepixAccess.local_status(record.remote_status, record.status)
        record.last_synced_at = @now
        record.save!
      end

      if record.access_until && record.access_until > @now && %w[active cancelled].include?(record.status)
        LivepixMembership.grant!(record)
      elsif record.granted || %w[active cancelled].include?(record.status)
        LivepixMembership.revoke!(record, now: @now)
      end
      record.reload
    end

    # Liga assinaturas ativas do LivePix a checkouts que ainda não receberam webhook.
    def reconcile_pending!(user: nil)
      pending = LivepixSubscription.pending_recent
      pending = pending.where(user_id: user.id) if user
      return 0 unless pending.exists?

      linked = 0
      # O filtro de status da API diferencia maiúsculas ("Active"): filtra aqui.
      @client.subscriptions.each do |remote|
        next unless LivepixAccess.normalize_status(remote["status"]) == "active"
        next if LivepixSubscription.where(livepix_subscription_id: remote["id"].to_s).exists?
        record = match_pending(remote, scope: pending)
        next unless record
        apply!(record, remote)
        linked += 1
      end
      linked
    end

    def sync_all!
      LivepixSubscription.tracked.find_each do |record|
        apply!(record, @client.subscription(record.livepix_subscription_id))
      rescue LivepixClient::NotFound
        record.update!(remote_status: "missing", last_synced_at: @now)
      rescue LivepixClient::Error => error
        log("falha ao conferir #{record.livepix_subscription_id}: #{error.message}")
      end
      reconcile_pending!
    end

    def self.close_abandoned!
      LivepixSubscription
        .where(status: "pending", livepix_subscription_id: nil)
        .where("created_at <= ?", LivepixSubscription::PENDING_WINDOW.ago)
        .update_all(status: "abandoned", updated_at: Time.zone.now)
    end

    private

    def match_pending(remote, scope: LivepixSubscription.pending_recent)
      username = remote["subscriber"].to_s.strip.delete_prefix("@")
      return nil if username.blank?

      created_at = LivepixAccess.parse_time(remote["createdAt"])
      candidates = scope.where("LOWER(username) = ?", username.downcase)
      candidates = candidates.where("created_at <= ?", created_at + CLOCK_SKEW) if created_at
      candidates.order(created_at: :desc).first
    end

    def log(message)
      Rails.logger.warn("[westan-vip-painel livepix] #{message}")
      nil
    end
  end
end
