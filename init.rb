Redmine::Plugin.register :redmine_tx_version_lock do
  name 'Redmine Tx Version Lock plugin'
  author 'KiHyun Kang'
  description '특정 목표버전을 잠그고 권한 있는 사용자만 해당 버전에 이슈를 배정할 수 있도록 하는 플러그인입니다.'
  version '0.0.1'
  url 'http://example.com/path/to/plugin'
  author_url 'http://example.com/about'

  settings default: { 
    'masters' => [], 
    'trackers' => [],
    'versions' => [],
    'exceptions' => '',
    'slack_token' => '',
    'slack_channel' => '',
    'slack_comment' => '',
    'max_estimated_hours' => 0
  }, partial: 'settings/tx_version_lock'

end


Rails.application.config.after_initialize do
  require_dependency File.expand_path('../lib/redmine_tx_version_lock_helper.rb', __FILE__)
  require_dependency File.expand_path('../lib/redmine_tx_version_lock/patches/issue_query_patch.rb', __FILE__)
end