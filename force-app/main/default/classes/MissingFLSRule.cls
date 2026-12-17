public class MissingFLSRule implements IAuditRule {
  public List<AuditFinding> runCheck() {
    List<String> objectsToCheck = new List<String>{
      'Account',
      'Opportunity',
      'Contact'
    };
    // lower-case "Object.Field" -> [object, field]
    Map<String, List<String>> candidates = new Map<String, List<String>>();

    for (String objName : objectsToCheck) {
      for (
        Schema.SObjectField field : Schema.getGlobalDescribe()
          .get(objName)
          .getDescribe()
          .fields.getMap()
          .values()
      ) {
        Schema.DescribeFieldResult d = field.getDescribe();
        // skip standard fields and fields that cannot carry FLS (e.g. required ones)
        if (!d.isCustom() || !d.isPermissionable())
          continue;
        String fullName = objName + '.' + d.getName();
        candidates.put(
          fullName.toLowerCase(),
          new List<String>{ objName, d.getName() }
        );
      }
    }

    // One query for all fields. Edit access implies Read, so Read is enough.
    Set<String> granted = new Set<String>();
    for (FieldPermissions fp : [
      SELECT Field
      FROM FieldPermissions
      WHERE SobjectType IN :objectsToCheck AND PermissionsRead = TRUE
    ]) {
      granted.add(fp.Field.toLowerCase());
    }

    List<AuditFinding> findings = new List<AuditFinding>();
    for (String key : candidates.keySet()) {
      if (granted.contains(key))
        continue;
      String objName = candidates.get(key)[0];
      String fieldName = candidates.get(key)[1];
      findings.add(
        new AuditFinding(
          'Missing Field Level Security',
          'High',
          'Security',
          objName,
          fieldName,
          'Field ' +
            objName +
            '.' +
            fieldName +
            ' has no Field-Level Security granted on any Profile or Permission Set.',
          'Grant Read access through a Permission Set, or remove the field if unused.'
        )
      );
    }
    return findings;
  }
}
