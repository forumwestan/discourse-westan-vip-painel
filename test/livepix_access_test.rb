# Testes locais das regras de acesso, sem Discourse: ruby test/access_test.rb
# Os testes com banco e HTTP ficam em spec/ (rodam numa instalação de desenvolvimento do Discourse).
require "minitest/autorun"
require_relative "../lib/westan_vip_painel/livepix_access"

class AccessTest < Minitest::Test
  A = WestanVipPainel::LivepixAccess
  DAY = 86_400
  NOW = Time.utc(2026, 12, 5, 12)
  RENEW = Time.utc(2027, 1, 5, 12)

  def until_for(status, renew: RENEW, previous: nil, cancel: false)
    A.access_until(status: status, renew_at: renew, previous: previous, grace_days: 3, now: NOW, cancel_immediately: cancel)
  end

  def test_active_gets_grace_after_renewal
    assert_equal RENEW + 3 * DAY, until_for("active")
  end

  def test_active_without_renewal_date_keeps_at_least_grace
    assert_equal NOW + 3 * DAY, until_for("active", renew: nil)
    assert_equal NOW + 9 * DAY, until_for("active", renew: nil, previous: NOW + 9 * DAY)
  end

  def test_cancelled_keeps_paid_period_only
    assert_equal RENEW, until_for("cancelled", previous: RENEW + 3 * DAY)
  end

  def test_cancelled_never_extends_access
    assert_equal NOW + DAY, until_for("cancelled", previous: NOW + DAY)
  end

  def test_cancelled_without_dates_ends_now
    assert_equal NOW, until_for("cancelled", renew: nil)
  end

  def test_cancel_immediately
    assert_equal NOW, until_for("cancelled", cancel: true)
  end

  def test_pending_changes_nothing
    assert_nil until_for("pending")
    assert_equal NOW + DAY, until_for("pending", previous: NOW + DAY)
  end

  def test_local_status
    assert_equal "active", A.local_status("active", "pending")
    assert_equal "cancelled", A.local_status("cancelled", "active")
    assert_equal "pending", A.local_status("pending", "pending")
    assert_equal "expired", A.local_status("weird", "expired")
  end

  def test_parse_time
    assert_equal Time.utc(2027, 1, 5, 12), A.parse_time("2027-01-05T12:00:00Z")
    assert_nil A.parse_time("")
    assert_nil A.parse_time("ontem")
    assert_nil A.parse_time(nil)
  end

  def test_plan_overrides
    assert_equal "p9", A.plan_id_for("anual", default: "p1", overrides: ["anual = p9", "mensal="])
    assert_equal "p1", A.plan_id_for("mensal", default: "p1", overrides: ["anual=p9", "mensal="])
    assert_nil A.plan_id_for("mensal", default: " ", overrides: [])
  end

  def test_same_username
    assert A.same_username?("@Maria", "maria")
    refute A.same_username?("maria", "mariana")
    refute A.same_username?(nil, "maria")
  end
end
