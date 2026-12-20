module Pos
  class SettleSanctions
    ACCOUNT_TYPES = %w[main extra].freeze

    def self.call(ids:, description:, account_type:)
      new(ids, description, account_type).call
    end

    def initialize(ids, description, account_type)
      @ids = Array(ids).map(&:to_i).uniq
      @description = description.to_s.strip
      @account_type = normalize_account_type(account_type)
    end

    def call
      sanctions = Sanction.where(id: @ids).to_a
      error = validation_error(sanctions)
      return { error: error, status: error_status(error) } if error

      entry = nil
      ActiveRecord::Base.transaction do
        entry = create_entry(sanctions)
        sanctions.each { |sanction| sanction.update!(settled: true, account_type: @account_type) }
      end

      refresh(sanctions, entry)
      { sanctions: sanctions, entry: entry, account_type: @account_type }
    end

    private

    def validation_error(sanctions)
      return "Sanctions are required" if @ids.empty?
      return "Sanction not found" if sanctions.size != @ids.size
      return "Description is required" if @description.blank?
      return "Sanction is settled" if sanctions.any?(&:settled?)
      return "Sanctions must share one type" if sanctions.map(&:type).uniq.size != 1
      return "Account type is required" if @account_type.blank?
      return "Account type is invalid" unless ACCOUNT_TYPES.include?(@account_type)

      nil
    end

    def error_status(error)
      error == "Sanction not found" ? :not_found : :unprocessable_entity
    end

    def create_entry(sanctions)
      amount = sanctions.sum { |sanction| sanction.amount.to_d }
      # Sanction payout settles INTO the account (payin); sanction payin deducts FROM the account (payout).
      entry_type = sanctions.first.type == "payout" ? "payin" : "payout"

      if @account_type == "extra"
        ExtraAccount.create!(amount: amount, type: entry_type, description: @description)
      else
        MainAccountExpense.create!(amount: amount, type: entry_type, description: @description)
      end
    end

    def refresh(sanctions, entry)
      sanctions.map { |sanction| [sanction.created_at.month, sanction.created_at.year] }.uniq.each do |month, year|
        UpdateSanctionsSummary.call(month: month, year: year)
      end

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
