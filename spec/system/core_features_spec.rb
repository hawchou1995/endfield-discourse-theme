# frozen_string_literal: true

# Parts of the core features examples can be skipped like so:
#   it_behaves_like "having working core features", skip_examples: %i[login likes]
#
# List of keywords for skipping examples:
# login, likes, profile, topics, topics:read, topics:reply, topics:create,
# search, search:quick_search, search:full_page
#
# For more details, see https://meta.discourse.org/t/-/361381
RSpec.describe "Core features" do
  fab!(:current_user) { Fabricate(:user, refresh_auto_groups: true) }
  let(:composer) { PageObjects::Components::Composer.new }

  before { upload_theme_or_component }

  # 跳过原因（与上游 themes/horizon/spec/system/core_features_spec.rb 一致）：
  # - search:quick_search：about.json 的 theme_site_settings 把 search_experience 设为
  #   search_field，头部不再渲染快速搜索图标；search:full_page 仍然执行。
  # - topics:create：Horizon 布局用主题自己的 sidebar-new-topic-button 取代头部
  #   #create-topic，下面用 /new-topic 路由直接覆盖同一行为。
  it_behaves_like "having working core features",
                  skip_examples: %i[search:quick_search topics:create]

  it "creates a new topic" do
    sign_in(current_user)
    visit("/new-topic")
    composer.fill_title("This is a new topic")
    composer.fill_content("This is a long enough sentence.")
    expect(page).to have_css(".d-editor-preview p", visible: true)
    within(".save-or-cancel") { click_button("Create Topic") }
    expect(page).to have_content("This is a new topic")
    expect(page).to have_content("This is a long enough sentence.")
  end
end
