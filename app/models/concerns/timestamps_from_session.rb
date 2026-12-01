module TimestampsFromSession
  extend ActiveSupport::Concern

  included do
    before_create :assign_timestamps_from_session
  end

  private

  def assign_timestamps_from_session
    source = session_for_timestamp
    return unless source&.session_date

    self.created_at ||= source.session_date
  end

  def session_for_timestamp
    return session if respond_to?(:session) && session
    return session_therapist.session if respond_to?(:session_therapist) && session_therapist

    nil
  end
end
