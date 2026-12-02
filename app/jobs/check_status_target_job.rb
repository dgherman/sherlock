class CheckStatusTargetJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(target)
    target.check! if target.is_enabled?
  end
end
