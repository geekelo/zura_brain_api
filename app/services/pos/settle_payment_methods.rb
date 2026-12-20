module Pos
  class SettlePaymentMethods
    ACCOUNT_TYPES = %w[main extra].freeze

    def self.call(ids:, account_type:, description: nil)
      new(ids, account_type, description).call
    end

    def initialize(ids, account_type, description = nil)
      @ids = Array(ids).map(&:to_i).uniq
      @account_type = normalize_account_type(account_type)
      @description = description.to_s.strip
    end

    def call
      payments = PaymentMethod.active.where(id: @ids).to_a
      error = validation_error(payments)
      return { error: error, status: error_status(error) } if error

      entry = nil
      ActiveRecord::Base.transaction do
        entry = create_entry(payments)
        payments.each { |payment| payment.update!(status: "refunded") }
      end

      refresh(entry)
      { payments: payments, entry: entry, account_type: @account_type }
    end

    private

    def validation_error(payments)
      return "Payments are required" if @ids.empty?
      return "Payment not found" if payments.size != @ids.size
      return "Payments must be nonrefunded" if payments.any? { |payment| payment.status != "nonrefunded" }
      return "Account type is required" if @account_type.blank?
      return "Account type is invalid" unless ACCOUNT_TYPES.include?(@account_type)

      nil
    end

    def error_status(error)
      error == "Payment not found" ? :not_found : :unprocessable_entity
    end

    def create_entry(payments)
      amount = payments.sum { |payment| payment.amount.to_d }
      text = @description.presence || "Payment settlement (#{payments.size})"

      if @account_type == "extra"
        ExtraAccount.create!(amount: amount, type: "payin", description: text)
      else
        MainAccountExpense.create!(amount: amount, type: "payin", description: text)
      end
    end

    def refresh(entry)
      if entry.is_a?(ExtraAccount)
        UpdateExtraAccountSummary.call(month: entry.created_at.month, year: entry.created_at.year)
      else
        UpdateMainAccount.call(month: entry.created_at.month, year: entry.created_at.year)
      end
    end

    def normalize_account_type(value)
      text = value.to_s.strip.downcase
      text = "extra" if text == "extra account"
      text = "main" if text == "main account"
      text.presence
    end
  end
end
