// Hourly, on the hour. Run this once from the org as a user who can see every case
// (an admin). Run it again only after you abort the old job, or you will stack schedules.
String jobName = 'SLA Breach Sweep';
List<CronTrigger> existing = [
    SELECT Id
    FROM CronTrigger
    WHERE CronJobDetail.Name = :jobName
];
if (existing.isEmpty()) {
    System.schedule(jobName, '0 0 * * * ?', new SlaBreachScheduler());
    System.debug('Scheduled ' + jobName);
} else {
    System.debug(jobName + ' is already scheduled.');
}
