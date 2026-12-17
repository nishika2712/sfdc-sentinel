@isTest
global class FlowNoFaultPathRuleMock implements HttpCalloutMock {
  global HTTPResponse respond(HTTPRequest req) {
    HttpResponse res = new HttpResponse();
    res.setHeader('Content-Type', 'application/json');
    res.setStatusCode(200);
    if (req.getEndpoint().contains('FlowDefinitionView')) {
      res.setBody(
        '{"records":[{"ApiName":"Test_Flow","ActiveVersionId":"301xx0000000001"}]}'
      );
    } else {
      res.setBody(
        '{"compositeResponse":[{"referenceId":"f0","httpStatusCode":200,' +
        '"body":{"Metadata":{"recordCreates":[{"name":"Create_Record","faultConnector":null}]}}}]}'
      );
    }
    return res;
  }
}
