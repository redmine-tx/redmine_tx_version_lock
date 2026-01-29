class AddFixedVersionChangedOnToIssues < ActiveRecord::Migration[5.2]
  def up
    unless column_exists?(:issues, :fixed_version_changed_on)
      add_column :issues, :fixed_version_changed_on, :datetime
      add_index :issues, :fixed_version_changed_on unless index_exists?(:issues, :fixed_version_changed_on)
    end
  end

  def down
    remove_index :issues, :fixed_version_changed_on if index_exists?(:issues, :fixed_version_changed_on)
    remove_column :issues, :fixed_version_changed_on if column_exists?(:issues, :fixed_version_changed_on)
  end
end
