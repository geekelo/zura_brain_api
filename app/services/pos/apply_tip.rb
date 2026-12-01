module Pos
  class ApplyTip
    def self.call(session_therapist:, tip_amount:)
      new(session_therapist, tip_amount).call
    end

    def initialize(session_therapist, tip_amount)
      @session_therapist = session_therapist
      @tip_amount = BigDecimal(tip_amount.to_s)
    end

    def call
      therapist_share = @tip_amount / 2
      extra_account_amount = @tip_amount / 2
      extra_amount = extra_account_amount * BigDecimal("0.8")
      tech_amount = extra_account_amount * BigDecimal("0.2")
      stamp = @session_therapist.session.session_date || Time.current

      extra_account = nil
      tech_account = nil
      periods = [[stamp.month, stamp.year]]

      ActiveRecord::Base.transaction do
        @session_therapist.update!(
          tip_amount: @tip_amount,
          tip_balance: therapist_share,
          created_at: stamp
        )

        tip_name = "Tip for #{@session_therapist.therapist.work_name}"
        extra_account = ExtraAccount.find_or_initialize_by(session_therapist: @session_therapist, type: "payin")
        periods << [extra_account.created_at.month, extra_account.created_at.year] if extra_account.created_at
        extra_account.update!(amount: extra_amount, description: tip_name, created_at: stamp)

        tech_account = extra_account.tech_payins_payout
        tech_account ||= TechPayinsPayout.find_or_initialize_by(session_therapist: @session_therapist, type: "payin")
        periods << [tech_account.created_at.month, tech_account.created_at.year] if tech_account.created_at
        tech_account.update!(
          extra_account: extra_account,
          session_therapist: @session_therapist,
          type: "payin",
          amount: tech_amount,
          description: tip_name,
          created_at: stamp
        )

        Pos::UpdateTherapistAccount.call(
          therapist: @session_therapist.therapist,
          month: stamp.month,
          year: stamp.year
        )
        periods.uniq.each do |month, year|
          Pos::UpdateTechAccountSummary.call(month: month, year: year)
          Pos::UpdateExtraAccountSummary.call(month: month, year: year)
        end
      end

      {
        session_therapist: @session_therapist,
        extra_account: extra_account,
        tech_account: tech_account
      }
    end
  end
end
