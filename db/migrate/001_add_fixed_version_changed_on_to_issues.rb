class AddFixedVersionChangedOnToIssues < ActiveRecord::Migration[5.2]
  def change
    add_column :issues, :fixed_version_changed_on, :datetime
    add_index :issues, :fixed_version_changed_on
  end
end
