module RedmineTxVersionLockHelper

  include Rails.application.routes.url_helpers
  
  module IssuePatch
    def self.included(base)
      base.class_eval do
        validate :validate_version_lock_permission
        before_save :record_version_change_log
      end
    end

    private

    # 나중에 공통 모듈로 뺴던가 하자
    def send_slack_message_with_token(channel, text)
      token = Setting.plugin_redmine_tx_version_lock['slack_token']
      uri = URI('https://slack.com/api/chat.postMessage')
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
    
      request = Net::HTTP::Post.new(uri)
      request['Content-Type'] = 'application/json'
      request['Authorization'] = "Bearer #{token}"
      
      request.body = {
        channel: channel,
        blocks: [
          {
            type: "section",
            text: {
              type: "mrkdwn",
              text: text
            }
          }
        ]
      }.to_json
    
      response = http.request(request)
      unless response.code == '200'
        Rails.logger.error "Slack message send error: #{response.code} #{response.body}"
      end
    end

    def check_fixed_version_id_changed?
        return true if new_record? || fixed_version_id_changed?
        return Issue.find(id).fixed_version_id != self.fixed_version_id
    end

    def milestone_days_for_title(selected_title)
      milestone_settings = Setting[:plugin_redmine_tx_milestone] || {}
      return 0 if selected_title.to_s.blank?
      milestone_settings
        .select { |k, v| k.to_s.start_with?('setting_milestone_title_') && v.to_s != '' }
        .map { |k, v|
          idx = k.to_s.sub('setting_milestone_title_', '')
          [v.to_s, milestone_settings["setting_milestone_days_#{idx}"].to_i]
        }.to_h[selected_title.to_s].to_i
    end

    def validate_version_lock_permission      
      # fixed_version_id가 없으면 체크하지 않음
      return unless fixed_version_id.present?

      # 비활성화 설정이 있으면 체크하지 않음
      return if Setting.plugin_redmine_tx_version_lock['disable'].to_i == 1

      masters = Setting.plugin_redmine_tx_version_lock['masters'].map(&:to_i)
      trackers = Setting.plugin_redmine_tx_version_lock['trackers'].map(&:to_i)
      versions = Setting.plugin_redmine_tx_version_lock['versions'].map(&:to_i)
      exceptions = Setting.plugin_redmine_tx_version_lock['exceptions'].to_s.split(',')

      # 마스터 유저면 패스
      return if masters.include?(User.current.id)

      # 제한된 트래커가 아니면 패스
      return unless trackers.include?(tracker_id)

      # 제한된 버전이 아니면 패스
      return if !versions.include?(fixed_version_id)

      # 버전 날자 설정이 안되어있으면 패스
      return unless fixed_version.effective_date.present?

      # 새로운 이슈이거나 fixed_version_id가 변경된 경우
      version_changed = check_fixed_version_id_changed?

      # 트래커가 제한 대상이 아닌 것에서 제한 대상으로 변경된 경우 (트래커 변경 우회 방지)
      tracker_became_restricted = !new_record? && tracker_id_changed? &&
                                  !trackers.include?(tracker_id_was.to_i)

      # 둘 다 아니면 패스
      return unless version_changed || tracker_became_restricted

      # 기존 버전에서 이후 버전으로 연기하는 경우 패스 (버전 변경일 때만)
      if version_changed && !new_record?
        old_vid = fixed_version_id_was.presence || Issue.find_by(id: id)&.fixed_version_id
        old_version = Version.find_by(id: old_vid) if old_vid
        if old_version&.effective_date.present? && fixed_version.effective_date >= old_version.effective_date
          return
        end
      end

      # 제목에 예외 문자열 포함되어 있으면 패스
      return if exceptions.any? { |exception_str| subject.to_s.include?(exception_str.to_s) }

      # 마일스톤 확정기간 이내면 패스
      if Setting[:plugin_redmine_tx_version_lock]['milestone_auto_lock'].present?
        selected_title = Setting[:plugin_redmine_tx_version_lock]['milestone_auto_lock'].to_s
        # 마일스톤 확정기간 이내면 패스 (임계일 <= 오늘 <= 마일스톤일)
        return if Date.today <= fixed_version.mark_date(selected_title)
      end

      # 상태 양호하고 이슈 완료일이 마감기간 이내면 패스
      if Setting[:plugin_redmine_tx_version_lock]['milestone_deadline'].present?
        selected_title = Setting[:plugin_redmine_tx_version_lock]['milestone_deadline'].to_s
        
        # 마감기간(임계일 ~ 마일스톤일) 이내이고 상태 양호하면 패스
        return if self.condition.to_s == '' && Date.today <= fixed_version.mark_date(selected_title)
      end

      # 상태 양호하고 부모 이슈이고 허용 가능한 예상 시간 이내이면 패스
      if Setting[:plugin_redmine_tx_version_lock]['max_estimated_hours'].present?
        max_estimated_hours = Setting[:plugin_redmine_tx_version_lock]['max_estimated_hours'].to_i
        if self.condition.to_s == '' && ( self.status.is_implemented? || ( self.total_estimated_hours != nil && self.total_estimated_hours <= max_estimated_hours ) ) then

          # 슬랙 통지는 부모 한건에만.
          if root? && Setting[:plugin_redmine_tx_version_lock]['slack_channel'].present? then
            # 슬랙 통지
            url = "#{Setting.protocol}://#{Setting.host_name}/issues/#{self.id}"
            if tracker_became_restricted
              slack_text = "*유형 변경 알림:* <#{url}|##{self.id} #{self.subject}> #{Setting[:plugin_redmine_tx_version_lock]['slack_comment'].to_s}\n" \
                "*목표버전:* #{fixed_version.name}\n" \
                "*변경 유형:* #{Tracker.find_by(id: tracker_id_was)&.name} → #{tracker.name}\n" \
                "*변경자:* #{User.current.name}\n" \
                "*예상시간:* #{self.total_estimated_hours.to_i}시간"
            else
              slack_text = "*이슈 이관 알림:* <#{url}|##{self.id} #{self.subject}> #{Setting[:plugin_redmine_tx_version_lock]['slack_comment'].to_s}\n" \
                "*목표버전:* #{fixed_version.name}\n" \
                "*이관자:* #{User.current.name}\n" \
                "*완료일:* #{self.due_date}\n" \
                "*예상시간:* #{self.total_estimated_hours.to_i}시간"
            end
            send_slack_message_with_token(
              Setting[:plugin_redmine_tx_version_lock]['slack_channel'], slack_text
            )
          end

          # return 하면 이관한 것임
          return
        end
      end

      # 그게 아니면 에러 발생      
      begin
        tracker_name = tracker.name
        version_name = fixed_version ? fixed_version.name : "알 수 없음"
        if tracker_became_restricted
          errors.add(:base, "#{version_name} 버전에 배정된 이슈의 유형을 #{tracker_name}(으)로 변경할 권한이 없습니다.")
        else
          errors.add(:base, "#{tracker_name} 유형을 #{version_name} 버전에 배정할 권한이 없습니다.")
        end
      rescue => e
        Rails.logger.error "Version lock validation error: #{e.message}"
        errors.add(:base, "버전 배정 권한이 없습니다.")
      end

    end

    def record_version_change_log
      if fixed_version_id_changed?
        self.fixed_version_changed_on = Time.now
      end
    end

    public

    def update_fixed_version_changed_on!
      # 최신 저널부터 역순으로 탐색
      last_version_change = journals.reorder(created_on: :desc).joins(:details).where(journal_details: { prop_key: 'fixed_version_id' }).first
      
      if last_version_change
        update_columns(fixed_version_changed_on: last_version_change.created_on)
      else
        # 변경 이력이 없으면 이슈 생성일로 설정 (혹은 nil로 둘 수도 있음)
        update_columns(fixed_version_changed_on: created_on)
      end
    end
  end
end

unless Issue.included_modules.include?(RedmineTxVersionLockHelper::IssuePatch)
  Issue.send(:include, RedmineTxVersionLockHelper::IssuePatch)
end