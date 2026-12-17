for (AuditFinding f : new FlowNoFaultPathRule().runCheck()) System.debug(f.fieldOrComponentName + ' | ' + f.issueDescription);
