# frozen_string_literal: true

class CreateWestanVipPainelLivepixSubscriptions < ActiveRecord::Migration[7.0]
  def change
    create_table :westan_vip_painel_livepix_subscriptions do |t|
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

    add_index :westan_vip_painel_livepix_subscriptions, :reference, unique: true
    add_index :westan_vip_painel_livepix_subscriptions,
              :livepix_subscription_id,
              unique: true,
              where: "livepix_subscription_id IS NOT NULL"
    add_index :westan_vip_painel_livepix_subscriptions, :user_id
    add_index :westan_vip_painel_livepix_subscriptions, %i[granted access_until]
    add_index :westan_vip_painel_livepix_subscriptions, %i[status created_at]
  end
end
