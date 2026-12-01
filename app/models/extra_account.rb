class ExtraAccount < ApplicationRecord
  include TimestampsFromSession

  self.inheritance_column = :_type_disabled

  belongs_to :session_therapist, optional: true
  has_one :tech_payins_payout, foreign_key: :extra_account_id, dependent: :destroy
end
