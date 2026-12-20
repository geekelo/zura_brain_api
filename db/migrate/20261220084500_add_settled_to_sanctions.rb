class AddSettledToSanctions < ActiveRecord::Migration[7.1]
  def change
    add_column :sanctions, :settled, :boolean, default: false, null: false
    add_column :sanctions, :account_type, :string
  end
end
