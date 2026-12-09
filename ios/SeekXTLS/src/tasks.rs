//! 在后台做请求和测试：一个共用的运行时，每件事一个编号，能按编号取消；做完、被取消、意外停下时都正好交回一次结果

use std::collections::HashMap;
use std::future::Future;
use std::marker::PhantomData;
use std::sync::{LazyLock, Mutex, MutexGuard, OnceLock};

use tokio::runtime::Runtime;
use tokio::sync::oneshot;

use crate::failure::Failure;

/// 运行时的线程数。请求和测试大多在等网络，两个线程同时跑几十个也够
const WORKER_THREADS: usize = 2;

static RUNTIME: OnceLock<Option<Runtime>> = OnceLock::new();
static RUNNING: LazyLock<Mutex<Running>> = LazyLock::new(|| Mutex::new(Running { next: 1, cancels: HashMap::new() }));

/// 正在做的事：编号和取消它用的信号
struct Running {
    next: u64,
    cancels: HashMap<u64, oneshot::Sender<()>>,
}

/// 共用的运行时，第一次用时建；系统给不出线程时为 None
pub fn runtime() -> Option<&'static Runtime> {
    RUNTIME
        .get_or_init(|| tokio::runtime::Builder::new_multi_thread().worker_threads(WORKER_THREADS).thread_name("seekx-tls").enable_all().build().ok())
        .as_ref()
}

/// 在后台做 work，马上返回编号（建不起运行时时为 0）。做完时把结果交给 deliver；被取消时交 `Cancelled`；
/// 意外停下（建不起运行时、代码出了错）时交 `Other`。deliver 正好调一次
pub fn spawn<T, W, D>(work: W, deliver: D) -> u64
where
    T: Send + 'static,
    W: Future<Output = T> + Send + 'static,
    D: FnOnce(Result<T, Failure>) + Send + 'static,
{
    let Some(runtime) = runtime() else {
        Delivery::new(0, deliver).finish(Err(Failure::Other));
        return 0;
    };
    let (cancel, cancelled) = oneshot::channel();
    let id = {
        let mut running = running();
        let id = running.next;
        running.next += 1;
        running.cancels.insert(id, cancel);
        id
    };
    let delivery = Delivery::new(id, deliver);
    runtime.spawn(async move {
        let outcome = tokio::select! {
            value = work => Ok(value),
            _ = cancelled => Err(Failure::Cancelled),
        };
        delivery.finish(outcome);
    });
    id
}

/// 取消编号是 id 的那件事；已经做完或者没有这个编号时什么也不做
pub fn cancel(id: u64) {
    if let Some(cancel) = running().cancels.remove(&id) {
        let _ = cancel.send(());
    }
}

fn running() -> MutexGuard<'static, Running> {
    RUNNING.lock().unwrap_or_else(|poisoned| poisoned.into_inner())
}

/// 交结果：正常时由 finish 交；没交就被扔掉了（做的时候出了错，任务被收掉）时交 `Other`。交过以后编号作废
struct Delivery<T, D: FnOnce(Result<T, Failure>)> {
    id: u64,
    deliver: Option<D>,
    _value: PhantomData<fn(T)>,
}

impl<T, D: FnOnce(Result<T, Failure>)> Delivery<T, D> {
    fn new(id: u64, deliver: D) -> Self {
        Delivery { id, deliver: Some(deliver), _value: PhantomData }
    }

    fn finish(mut self, outcome: Result<T, Failure>) {
        self.deliver(outcome);
    }

    fn deliver(&mut self, outcome: Result<T, Failure>) {
        if let Some(deliver) = self.deliver.take() {
            running().cancels.remove(&self.id);
            deliver(outcome);
        }
    }
}

impl<T, D: FnOnce(Result<T, Failure>)> Drop for Delivery<T, D> {
    fn drop(&mut self) {
        self.deliver(Err(Failure::Other));
    }
}
