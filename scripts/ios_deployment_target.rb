# Keep the app's supported minimum without lowering a pod's own requirement.
def ensure_minimum_ios_deployment_target(config, minimum = '15.0')
  current = config.build_settings['IPHONEOS_DEPLOYMENT_TARGET']
  if current.nil? || Gem::Version.new(current) < Gem::Version.new(minimum)
    config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = minimum
  end
end
