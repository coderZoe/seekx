import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.CacheableTask
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFile
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputFile
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.SkipWhenEmpty
import org.gradle.api.tasks.TaskAction
import java.io.DataInputStream
import java.io.File
import javax.xml.stream.XMLInputFactory
import javax.xml.stream.XMLStreamConstants

/** 查编译出的类有没有调用安卓 minSdk 上没有的系统方法：每个调用拿去查安卓 SDK 自带的 api-versions.xml，高于 minSdk 的、安卓上根本没有的都列出来，构建失败；lambda 和字符串拼接用的引导方法不查 */
@CacheableTask
abstract class MinSdkApiCheck : DefaultTask() {
    /** 要查的类所在的目录 */
    @get:InputFiles
    @get:SkipWhenEmpty
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val classes: ConfigurableFileCollection

    /** SDK 里编译版本那一份平台的 api-versions.xml */
    @get:InputFile
    @get:PathSensitive(PathSensitivity.NONE)
    abstract val apiVersions: RegularFileProperty

    @get:Input
    abstract val minSdk: Property<Int>

    /** 查出的问题，一行一个，没有问题时是空的 */
    @get:OutputFile
    abstract val report: RegularFileProperty

    @TaskAction
    fun check() {
        val api = PlatformApi.read(apiVersions.get().asFile)
        val problems = mutableListOf<String>()
        classes.asFileTree.matching { include("**/*.class") }.visit {
            if (!isDirectory) references(file).mapNotNullTo(problems) { api.problem(it, minSdk.get())?.let { problem -> "$relativePath：$problem" } }
        }
        val lines = problems.distinct().sorted()
        report.get().asFile.writeText(lines.joinToString("\n"))
        if (lines.isNotEmpty()) throw GradleException("调用了安卓 API ${minSdk.get()} 上没有的方法，老系统上一执行就崩：\n" + lines.joinToString("\n"))
    }
}

/** 类文件里引用的一个方法或字段：owner 是类名（斜杠分隔），member 是方法名加描述符，字段只有名字 */
private data class Reference(val owner: String, val member: String)

/** 读类文件的常量池，取出引用的方法和字段，引导方法（常量池里 MethodHandle 指向的）除外 */
private fun references(file: File): List<Reference> = DataInputStream(file.inputStream().buffered()).use { input ->
    input.skipBytes(8)
    val count = input.readUnsignedShort()
    val texts = arrayOfNulls<String>(count)
    val classNames = IntArray(count)
    val nameAndTypes = arrayOfNulls<IntArray>(count)
    val members = mutableMapOf<Int, IntArray>()
    val handles = mutableSetOf<Int>()
    var index = 1
    while (index < count) {
        when (val tag = input.readUnsignedByte()) {
            UTF8 -> texts[index] = input.readUTF()
            CLASS -> classNames[index] = input.readUnsignedShort()
            FIELD, METHOD, INTERFACE_METHOD -> members[index] = intArrayOf(tag, input.readUnsignedShort(), input.readUnsignedShort())
            NAME_AND_TYPE -> nameAndTypes[index] = intArrayOf(input.readUnsignedShort(), input.readUnsignedShort())
            METHOD_HANDLE -> {
                input.readUnsignedByte()
                handles += input.readUnsignedShort()
            }
            STRING, METHOD_TYPE, MODULE, PACKAGE -> input.skipBytes(2)
            INTEGER, FLOAT, DYNAMIC, INVOKE_DYNAMIC -> input.skipBytes(4)
            LONG, DOUBLE -> {
                input.skipBytes(8)
                index++
            }
            else -> throw GradleException("${file.name} 的常量池里有不认识的类型 $tag")
        }
        index++
    }
    members.filterKeys { it !in handles }.values.map { (tag, owner, nameAndType) ->
        val (name, type) = nameAndTypes[nameAndType]!!
        Reference(texts[classNames[owner]]!!, if (tag == FIELD) texts[name]!! else texts[name] + texts[type])
    }
}

/** 常量池里各类条目的标记，见 JVM 规范 4.4 */
private const val UTF8 = 1
private const val INTEGER = 3
private const val FLOAT = 4
private const val LONG = 5
private const val DOUBLE = 6
private const val CLASS = 7
private const val STRING = 8
private const val FIELD = 9
private const val METHOD = 10
private const val INTERFACE_METHOD = 11
private const val NAME_AND_TYPE = 12
private const val METHOD_HANDLE = 15
private const val METHOD_TYPE = 16
private const val DYNAMIC = 17
private const val INVOKE_DYNAMIC = 18
private const val MODULE = 19
private const val PACKAGE = 20

/** 安卓平台提供的类：每个类、方法、字段从哪个 API 起有，类继承了谁。只管系统自带的包，三方库和 Kotlin 标准库打包在 app 里 */
private class PlatformApi(private val classes: Map<String, PlatformClass>) {
    class PlatformClass(val since: Int, val members: Map<String, Int>, val parents: List<String>)

    /** 这个引用在 minSdk 上有什么问题，没问题时为 null */
    fun problem(reference: Reference, minSdk: Int): String? {
        if (PLATFORM_PACKAGES.none(reference.owner::startsWith)) return null
        val owner = classes[reference.owner] ?: return "${reference.owner} 安卓上没有这个类"
        val since = sinceOf(reference.owner, reference.member, mutableSetOf()) ?: return "${reference.owner}.${reference.member} 安卓上没有"
        val needed = maxOf(owner.since, since)
        return if (needed > minSdk) "${reference.owner}.${reference.member} 安卓 API $needed 起才有" else null
    }

    /** 成员从哪个 API 起有，自己没有的到父类和接口里找 */
    private fun sinceOf(owner: String, member: String, seen: MutableSet<String>): Int? {
        val type = classes[owner]?.takeIf { seen.add(owner) } ?: return null
        return type.members[member] ?: type.parents.firstNotNullOfOrNull { sinceOf(it, member, seen) }
    }

    companion object {
        private val PLATFORM_PACKAGES = listOf("java/", "javax/", "android/")

        /** 读 api-versions.xml。since 有的写成 37.0 这样，只看主版本；成员没写 since 的和所在的类一样 */
        fun read(file: File): PlatformApi {
            val classes = mutableMapOf<String, PlatformClass>()
            val reader = XMLInputFactory.newInstance().createXMLStreamReader(file.inputStream().buffered())
            var name = ""
            var since = 1
            var members = mutableMapOf<String, Int>()
            var parents = mutableListOf<String>()
            fun level(text: String?, default: Int) = text?.substringBefore('.')?.toInt() ?: default
            while (reader.hasNext()) {
                when (reader.next()) {
                    XMLStreamConstants.START_ELEMENT -> when (reader.localName) {
                        "class" -> {
                            name = reader.getAttributeValue(null, "name")
                            since = level(reader.getAttributeValue(null, "since"), 1)
                            members = mutableMapOf()
                            parents = mutableListOf()
                        }
                        "method", "field" -> members[reader.getAttributeValue(null, "name")] = level(reader.getAttributeValue(null, "since"), since)
                        "extends", "implements" -> parents += reader.getAttributeValue(null, "name")
                    }
                    XMLStreamConstants.END_ELEMENT -> if (reader.localName == "class") classes[name] = PlatformClass(since, members, parents)
                }
            }
            reader.close()
            return PlatformApi(classes)
        }
    }
}
