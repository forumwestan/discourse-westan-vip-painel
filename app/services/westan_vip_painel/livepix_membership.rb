# frozen_string_literal: true

module WestanVipPainel
  # Coloca e tira o assinante do grupo VIP.
  # Quem já estava no grupo antes da primeira assinatura (incluído à mão) nunca é removido por este plugin.
  class LivepixMembership
    class << self
      def group!
        value = SiteSetting.westan_vip_painel_premium_group.to_s.strip.delete_prefix("@")
        group = Group.find_by(id: value.to_i) if value.match?(/\A\d+\z/)
        group ||= Group.where("LOWER(name) = ?", value.downcase).first if value.present?
        raise Discourse::InvalidAccess.new("LivePix: grupo VIP configurado não existe") unless group && !group.automatic?
        group
      end

      def grant!(record)
        user = record.user
        return unless user

        group = group!
        DistributedMutex.synchronize("westan_vip_painel_livepix_member_#{user.id}") do
          record.reload
          member = GroupUser.exists?(group_id: group.id, user_id: user.id)
          unless record.granted
            other = LivepixSubscription.granted.where(user_id: user.id).where.not(id: record.id).first
            record.remove_membership_on_expiry = other ? other.remove_membership_on_expiry : !member
            record.granted = true
          end
          group.add(user) unless member
          record.save!
        end
      end

      def revoke!(record, now: Time.zone.now)
        user = record.user
        DistributedMutex.synchronize("westan_vip_painel_livepix_member_#{record.user_id}") do
          record.reload
          was_granted = record.granted
          record.granted = false
          record.status = "expired" if %w[active cancelled].include?(record.status)
          record.save!
          next unless was_granted && user && record.remove_membership_on_expiry

          still_active =
            LivepixSubscription.granted.where(user_id: user.id).where("access_until > ?", now).exists?
          next if still_active

          group = group!
          group.remove(user) if GroupUser.exists?(group_id: group.id, user_id: user.id)
        end
      end

      def expire_due!(now: Time.zone.now)
        LivepixSubscription
          .granted
          .where("access_until IS NULL OR access_until <= ?", now)
          .find_each { |record| revoke!(record, now: now) }
      end
    end
  end
end
