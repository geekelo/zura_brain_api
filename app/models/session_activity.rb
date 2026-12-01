class SessionActivity < ApplicationRecord
  include TimestampsFromSession

  belongs_to :session
  belongs_to :therapist
end
