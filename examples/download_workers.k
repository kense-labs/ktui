// Worker side of the inline download simulator. Only the UI owns a
// terminal. A job is copied to one worker, updates go to a shared FIFO.
namespace download_workers;

import os;
import channel;

struct Job { id: i64, size: i64 }
struct Update { worker: i64, id: i64, downloaded: i64, done: bool }
struct Pool {
    inbox:   channel::Channel<Job>[4],
    updates: channel::Channel<Update>,
    threads: i64[4],
}

thread_fn simulate(worker: i64, input: u64, output: u64) {
    let jobs = channel::Channel<Job> { id: input };
    let updates = channel::Channel<Update> { id: output };
    loop {
        let job, ok = channel::recv_async(jobs).join();
        if !ok || channel::is_closed(updates) { return; }
        var downloaded = 0;
        while downloaded < job.size {
            sleep_ms(100);
            downloaded += 10;
            if downloaded > job.size { downloaded = job.size; }
            if !channel::send_async(updates, Update { worker, job.id, downloaded, false }).join() { return; }
        }
        if !channel::send_async(updates, Update { worker, job.id, downloaded, true }).join() { return; }
    }
}

fn start(capacity: i64 = 32) -> Pool {
    var pool = Pool { inbox: [channel::Channel<Job> { id: 0 }; 4],
        updates: channel::open<Update>(capacity), threads: [0; 4] };
    for i in 4 {
        let jobs = channel::open<Job>(1);
        pool.inbox[i] = jobs;
        pool.threads[i] = thread_spawn(simulate, i, jobs.id, pool.updates.id);
    }
    return pool;
}

fn submit(pool: const Pool&, worker: i64, id: i64, size: i64) -> bool {
    return channel::try_send(pool.inbox[worker], Job { id, size }) == 1;
}

fn poll(pool: const Pool&) -> Update, i32 {
    return channel::try_recv(pool.updates);
}

fn stop(pool: const Pool&) {
    // Closing both directions wakes idle receivers and senders blocked
    // on backpressure. Do not release any handle until every join returns.
    channel::close(pool.updates);
    for jobs in pool.inbox { channel::close(jobs); }
    for thread in pool.threads { assert(thread_wait(thread)); }
    for jobs in pool.inbox { channel::release(jobs); }
    channel::release(pool.updates);
}
