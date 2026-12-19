##! Read Google Cloud resources. This module can only send GET requests, and only to the two hosts below.

const HOSTS = ["https://compute.googleapis.com/", "https://iam.googleapis.com/"]

## A read that was not attempted or did not succeed.
export error ReadError = Refused | Failed

## Fetch every URL at once. A resource that does not exist is null.
export proc fetch(token: Str, urls: List[Str]) [net, error] -> Result[List[Any], Error] {
  for url in urls {
    if true not in [url.starts_with(host) for host in HOSTS] { return Err(ReadError.Refused(f"not a Google Cloud API address: {url}")) }
  }
  let requests = [
    {method: "GET", url, headers: [{name: "Authorization", value: f"Bearer {token}"}], timeout: 10s, max_body_bytes: 1048576, redirects: 0}
    for url in urls
  ]
  var found: List[Any] = []
  for index, reply in net.request_many({requests, concurrency: 8})? {
    let response = reply?
    if response.status == 404 {
      found = [@found, null]
    } else if response.status == 200 {
      found = [@found, json.decode(response.body.utf8()?)?]
    } else {
      return Err(ReadError.Failed(f"HTTP {response.status} from {urls[index]}"))
    }
  }
  Ok(found)
}
