# A tracker the member set up with the user script that hasn't sent its first update yet
# (Sites::ConnectionsController#finish_user_script). Connection.report! removes it with that update.
class PendingConnection < ApplicationRecord
  belongs_to :user
  belongs_to :site
end
