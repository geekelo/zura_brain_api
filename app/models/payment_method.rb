class PaymentMethod < ApplicationRecord
  include TimestampsFromSession

  self.inheritance_column = :_type_disabled

  belongs_to :session

  STATUSES = %w[pending refunded ok nonrefunded].freeze

  scope :active, -> { where(deleted_at: nil) }

  validates :amount, presence: true, numericality: { greater_than: 0 }
  validates :status, inclusion: { in: STATUSES }
end
