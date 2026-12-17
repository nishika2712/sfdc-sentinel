public class FlowNoFaultPathRule implements IAuditRule {
  private static final String BASE = 'callout:Sentinel_Tooling_API';
  private static final String API = '/services/data/v60.0';
  private static final Integer BATCH_SIZE = 25; // composite subrequest limit
  private static final List<String> RISKY = new List<String>{
    'recordCreates',
    'recordUpdates',
    'recordDeletes',
    'actionCalls'
  };

  public List<AuditFinding> runCheck() {
    List<AuditFinding> findings = new List<AuditFinding>();
    String soql =
      'SELECT ApiName, ActiveVersionId FROM FlowDefinitionView ' +
      'WHERE IsActive = true AND ProcessType IN (\'Flow\', \'AutoLaunchedFlow\')';
    String path = API + '/query/?q=' + EncodingUtil.urlEncode(soql, 'UTF-8');
    List<Map<String, Object>> flows = new List<Map<String, Object>>();

    while (path != null) {
      HttpResponse res = send('GET', path, null);
      if (res.getStatusCode() != 200) {
        findings.add(
          error('Could not list flows. HTTP ' + res.getStatusCode())
        );
        return findings;
      }
      Map<String, Object> page = (Map<String, Object>) JSON.deserializeUntyped(
        res.getBody()
      );
      for (Object o : (List<Object>) page.get('records')) {
        Map<String, Object> flow = (Map<String, Object>) o;
        if (((String) flow.get('ActiveVersionId'))?.startsWith('301') == true)
          flows.add(flow);
      }
      path = (String) page.get('nextRecordsUrl');
    }

    for (Integer start = 0; start < flows.size(); start += BATCH_SIZE) {
      if (Limits.getCallouts() >= Limits.getLimitCallouts() - 5) {
        findings.add(
          error(
            'Stopped near the callout limit. Unchecked flows: ' +
            (flows.size() - start)
          )
        );
        break;
      }
      checkBatch(flows, start, findings);
    }
    return findings;
  }

  private void checkBatch(
    List<Map<String, Object>> flows,
    Integer start,
    List<AuditFinding> findings
  ) {
    List<Object> subRequests = new List<Object>();
    Map<String, String> names = new Map<String, String>();
    for (
      Integer i = start; i < Math.min(start + BATCH_SIZE, flows.size()); i++
    ) {
      String ref = 'f' + i;
      names.put(ref, (String) flows[i].get('ApiName'));
      subRequests.add(
        new Map<String, Object>{
          'method' => 'GET',
          'referenceId' => ref,
          'url' => API +
          '/tooling/sobjects/Flow/' +
          (String) flows[i].get('ActiveVersionId')
        }
      );
    }

    HttpResponse res = send(
      'POST',
      API + '/tooling/composite',
      JSON.serialize(
        new Map<String, Object>{ 'compositeRequest' => subRequests }
      )
    );
    if (res.getStatusCode() != 200) {
      findings.add(
        error('Could not read flow metadata. HTTP ' + res.getStatusCode())
      );
      return;
    }

    Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
      res.getBody()
    );
    for (Object o : (List<Object>) body.get('compositeResponse')) {
      Map<String, Object> sub = (Map<String, Object>) o;
      String name = names.get((String) sub.get('referenceId'));
      if ((Integer) sub.get('httpStatusCode') != 200) {
        findings.add(error('Could not read metadata for flow ' + name));
      } else if (lacksFaultPath((Map<String, Object>) sub.get('body'))) {
        findings.add(
          new AuditFinding(
            'Flow No Fault Path',
            'Medium',
            'Automation',
            'Flow',
            name,
            'Flow ' +
              name +
              ' has Record/Action elements with no fault connector.',
            'Add a fault path that logs the error or notifies an admin.'
          )
        );
      }
    }
  }

  private Boolean lacksFaultPath(Map<String, Object> flowData) {
    Map<String, Object> metadata = (Map<String, Object>) flowData.get(
      'Metadata'
    );
    if (metadata == null)
      return false;
    for (String key : RISKY) {
      List<Object> elements = (List<Object>) metadata.get(key);
      if (elements == null)
        continue;
      for (Object el : elements) {
        if (((Map<String, Object>) el).get('faultConnector') == null)
          return true;
      }
    }
    return false;
  }

  private HttpResponse send(String method, String path, String body) {
    HttpRequest req = new HttpRequest();
    req.setEndpoint(BASE + path);
    req.setMethod(method);
    req.setHeader('Content-Type', 'application/json');
    if (body != null)
      req.setBody(body);
    return new Http().send(req);
  }

  private AuditFinding error(String message) {
    return new AuditFinding(
      'Flow No Fault Path',
      'Medium',
      'Automation',
      'N/A',
      'N/A',
      message,
      'Check the Named Credential, Tooling API access and org limits.'
    );
  }
}
