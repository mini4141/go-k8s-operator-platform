// Creates the platform-ci pipeline from /repo/ci/Jenkinsfile on first start and runs it once.
import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition
import org.jenkinsci.plugins.workflow.job.WorkflowJob

def jenkins = Jenkins.get()
if (jenkins.getItem('platform-ci') == null) {
  def job = jenkins.createProject(WorkflowJob, 'platform-ci')
  job.setDefinition(new CpsFlowDefinition(new File('/repo/ci/Jenkinsfile').text, true))
  job.save()
  job.scheduleBuild2(5)
}
