const liveRouteBaseUrl = String.fromEnvironment('HUMAN_LIVE_BASE_URL');
const liveRouteAccessToken = String.fromEnvironment('HUMAN_LIVE_ACCESS_TOKEN');

const _localHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};

bool get hasLiveRouteProvider =>
    liveRouteAccessToken.isNotEmpty &&
    isLiveRouteBaseUrl(Uri.tryParse(liveRouteBaseUrl));

bool isLiveRouteBaseUrl(Uri? url) =>
    url != null &&
    url.hasAuthority &&
    url.host.isNotEmpty &&
    url.userInfo.isEmpty &&
    !url.hasQuery &&
    !url.hasFragment &&
    (url.scheme == 'https' ||
        (url.scheme == 'http' && _localHosts.contains(url.host)));
