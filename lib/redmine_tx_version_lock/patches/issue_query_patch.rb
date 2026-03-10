module RedmineTxVersionLock
  module Patches
    module IssueQueryPatch
      def self.included(base)
        base.class_eval do
          # 컬럼 추가
          # :sortable => DB컬럼명
          # :groupable => true (그룹화 가능 여부)
          add_available_column QueryColumn.new(:fixed_version_changed_on,
            :sortable => "#{Issue.table_name}.fixed_version_changed_on",
            :default_order => 'desc',
            :groupable => true
          )

          # 필터 추가를 위해 메소드 오버라이딩 (alias_method chain 패턴)
          alias_method :initialize_available_filters_without_tx_version_lock, :initialize_available_filters
          alias_method :initialize_available_filters, :initialize_available_filters_with_tx_version_lock
        end
      end

      def initialize_available_filters_with_tx_version_lock
        initialize_available_filters_without_tx_version_lock
        
        # 날짜 필터 추가 (:date, :date_past 등 사용 가능)
        add_available_filter "fixed_version_changed_on", :type => :date_past
      end
    end
  end
end

# Rails 초기화 후 실행되도록 설정된 곳에서 require 되거나, 여기서 직접 include 시도
unless IssueQuery.included_modules.include?(RedmineTxVersionLock::Patches::IssueQueryPatch)
  IssueQuery.send(:include, RedmineTxVersionLock::Patches::IssueQueryPatch)
end
