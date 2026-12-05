# frozen_string_literal: true

class CreateWestanVipPainelLivepixSubscriptions < ActiveRecord::Migration[7.0]
  def change
    create_table :westan_vip_painel_livepix_subscriptions, if_not_exists: true do |t|
      t.bigint :user_id, null: false
      t.string :username, null: false
      t.string :plano, null: false
      t.string :plan_id
      t.string :reference, null: false
      t.string :livepix_subscription_id
      t.string :status, null: false, default: "pending"
      t.string :remote_status
      t.datetime :renew_at
      t.datetime :access_until
      t.boolean :granted, null: false, default: false
      t.boolean :remove_membership_on_expiry, null: false, default: true
      t.datetime :last_synced_at
      t.timestamps
    end

    # Nomes curtos: o Postgres aceita no máximo 63 caracteres.
    add_index :westan_vip_painel_livepix_subscriptions,
              :reference,
              unique: true,
              name: "idx_wvp_livepix_subs_reference",
              if_not_exists: true
    add_index :westan_vip_painel_livepix_subscriptions,
              :livepix_subscription_id,
              unique: true,
              where: "livepix_subscription_id IS NOT NULL",
              name: "idx_wvp_livepix_subs_remote_id",
              if_not_exists: true
    add_index :westan_vip_painel_livepix_subscriptions, :user_id, name: "idx_wvp_livepix_subs_user",
              if_not_exists: true
    add_index :westan_vip_painel_livepix_subscriptions,
              %i[granted access_until],
              name: "idx_wvp_livepix_subs_granted",
              if_not_exists: true
    add_index :westan_vip_painel_livepix_subscriptions,
              %i[status created_at],
              name: "idx_wvp_livepix_subs_status",
              if_not_exists: true
  end
end
