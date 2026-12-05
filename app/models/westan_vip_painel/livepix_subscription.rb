# frozen_string_literal: true

module WestanVipPainel
  class LivepixSubscription < ActiveRecord::Base
    self.table_name = "westan_vip_painel_livepix_subscriptions"

    STATUSES = %w[pending active cancelled expired abandoned].freeze
    # Checkout sem pagamento confirmado depois disso vira "abandoned".
    PENDING_WINDOW = 3.days

    belongs_to :user

    validates :reference, presence: true, uniqueness: true
    validates :status, inclusion: { in: STATUSES }

    scope :granted, -> { where(granted: true) }
    scope :pending_recent, -> { where(status: "pending", livepix_subscription_id: nil).where("created_at > ?", PENDING_WINDOW.ago) }
    # Assinaturas que o job confere na API. Vencidas há pouco entram também,
    # para pegar uma renovação cujo webhook se perdeu.
    scope :tracked,
          -> {
            where.not(livepix_subscription_id: nil).where(
              "status IN ('pending', 'active', 'cancelled') OR (status = 'expired' AND updated_at > ?)",
              30.days.ago,
            )
          }

    def as_admin_json
      {
        id: id,
        username: user&.username || username,
        plano: plano,
        status: status,
        remote_status: remote_status,
        livepix_subscription_id: livepix_subscription_id,
        renew_at: renew_at,
        access_until: access_until,
        granted: granted,
        created_at: created_at,
        last_synced_at: last_synced_at,
      }
    end
  end
end
