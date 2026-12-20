class Session < ApplicationRecord
  belongs_to :client

  belongs_to :session_creator,
             class_name: "Therapist",
             optional: true

  has_many :session_therapists,
           dependent: :destroy

  has_many :session_activities,
           dependent: :destroy

  has_many :payment_methods,
           -> { where(deleted_at: nil) },
           dependent: :destroy

  # Includes soft-deleted rows so they no longer block deleting the session.
  has_many :all_payment_methods,
           class_name: "PaymentMethod",
           dependent: :delete_all

  has_many :client_supports, dependent: :destroy
  has_many :stakes_accounts, dependent: :destroy
  has_many :admin_notes, dependent: :destroy
  has_many :disputes, dependent: :destroy

  has_many :therapists,
           through: :session_therapists

  accepts_nested_attributes_for :session_therapists,
                                allow_destroy: true

  scope :by_cycle, -> { order(:cycle, :cycle_length) }

  after_commit :sync_stakes_account, on: [:create, :update]
  after_commit :sync_record_timestamps_from_session_date, on: [:create, :update]

  def as_json(options = nil)
    options = (options || {}).deep_dup
    included = options[:include].is_a?(Hash) ? options[:include] : {}
    included[:payment_methods] ||= {}
    options[:include] = included
    super(options)
  end

  before_create :generate_session_code
  before_create :initialize_comments
  before_save :clear_cycle_length_when_off_cycle

  private

  def generate_session_code
    self.session_code = SecureRandom.uuid if session_code.blank?
  end

  def initialize_comments
    self.comments = [] if comments.blank?
  end

  def clear_cycle_length_when_off_cycle
    self.cycle_length = nil if off_cycle?
  end

  def sync_stakes_account
    return unless previously_new_record? || saved_change_to_amount?

    Pos::SyncStakesAccount.call(self)
  end

  def sync_record_timestamps_from_session_date
    return if session_date.blank?
    return unless previously_new_record? || saved_change_to_session_date?

    previous = saved_change_to_session_date? ? attribute_before_last_save(:session_date) : nil
    Pos::SyncSessionRecordTimestamps.call(session: self, previous_date: previous)
  end

  public

  def refresh_tipped!
    tipped = session_therapists.where("tip_balance > 0").count
    history = (session_history || {}).to_h.stringify_keys
    history["tipped"] = tipped
    update_columns(session_history: history)
  end
end