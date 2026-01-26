module RedmineTxVersionLock
  module Patches
    module IssueQueryPatch
      def self.included(base)
        base.class_eval do
          extend TxBaseHelper::IssueQueryColumnHelper
          include TxBaseHelper::IssueQueryColumnHelper

          # 컬럼 추가
          add_issue_column :fixed_version_changed_on

          # 필터 추가를 위해 메소드 오버라이딩 (alias_method chain 패턴)
          alias_method :initialize_available_filters_without_tx_version_lock, :initialize_available_filters
          alias_method :initialize_available_filters, :initialize_available_filters_with_tx_version_lock
        end
      end

      def initialize_available_filters_with_tx_version_lock
        initialize_available_filters_without_tx_version_lock

        # 날짜 필터 추가
        add_issue_date_filter :fixed_version_changed_on
      end
    end
  end
end

# Rails 초기화 후 실행되도록 설정된 곳에서 require 되거나, 여기서 직접 include 시도
unless IssueQuery.included_modules.include?(RedmineTxVersionLock::Patches::IssueQueryPatch)
  IssueQuery.send(:include, RedmineTxVersionLock::Patches::IssueQueryPatch)
end
