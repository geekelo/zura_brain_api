module Pos
  class SyncSessionRecordTimestamps
    def self.call(session:, previous_date: nil)
      new(session, previous_date).call
    end

    def initialize(session, previous_date)
      @session = session
      @previous_date = previous_date
    end

    def call
      stamp = @session.session_date
      return if stamp.blank?

      periods = []
      periods << [@previous_date.month, @previous_date.year] if @previous_date
      periods << [stamp.month, stamp.year]

      ActiveRecord::Base.transaction do
        link_ids = @session.session_therapists.pluck(:id)

        @session.session_therapists.update_all(created_at: stamp)
        @session.session_activities.update_all(created_at: stamp)
        @session.all_payment_methods.update_all(created_at: stamp)
        @session.client_supports.update_all(created_at: stamp)
        @session.stakes_accounts.update_all(created_at: stamp)
        @session.admin_notes.update_all(created_at: stamp)
        @session.disputes.update_all(created_at: stamp)

        if link_ids.any?
          ExtraAccount.where(session_therapist_id: link_ids).find_each do |row|
            periods << [row.created_at.month, row.created_at.year] if row.created_at
          end
          TechPayinsPayout.where(session_therapist_id: link_ids).find_each do |row|
            periods << [row.created_at.month, row.created_at.year] if row.created_at
          end

          ExtraAccount.where(session_therapist_id: link_ids).update_all(created_at: stamp)
          TechPayinsPayout.where(session_therapist_id: link_ids).update_all(created_at: stamp)
        end
      end

      refresh_tip_summaries(periods.uniq)
    end

    private

    def refresh_tip_summaries(periods)
      periods.each do |month, year|
        Pos::UpdateExtraAccountSummary.call(month: month, year: year)
        Pos::UpdateTechAccountSummary.call(month: month, year: year)
      end

      @session.session_therapists.includes(:therapist).find_each do |link|
        next unless link.therapist

        periods.each do |month, year|
          Pos::UpdateTherapistAccount.call(
            therapist: link.therapist,
            month: month,
            year: year
          )
        end
      end
    end
  end
end
