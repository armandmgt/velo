class AddTagsToPlannedRoutes < ActiveRecord::Migration[8.1]
  def change
    add_column :planned_routes, :tags, :text, array: true, default: [], null: false
  end
end
