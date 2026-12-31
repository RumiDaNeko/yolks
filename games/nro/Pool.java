import java.io.*;
import java.net.*;
import java.awt.*;
import java.lang.reflect.*;
import java.util.*;
public class Pool {
 static final ArrayList<ClassLoader> loaders=new ArrayList<>();
 static URL[] urls;
 static void launch(int n,String game,boolean test) throws Exception {
   File home=new File("slots/"+n+"/.microemulator").getCanonicalFile();
   if(!home.mkdirs()&&!home.isDirectory()) throw new IOException(home.toString());
   URLClassLoader cl=new URLClassLoader(urls,ClassLoader.getSystemClassLoader().getParent());
   loaders.add(cl);
   Class<?> config=cl.loadClass("org.microemu.app.Config");
   Field field=config.getDeclaredField("meHome");
   field.setAccessible(true);
   field.set(null,home);
   if(!home.equals(config.getMethod("getConfigPath").invoke(null))) throw new AssertionError();
   Class<?> main=cl.loadClass("org.microemu.app.Main");
   System.out.println("Slot "+n+" config "+home);
   if(test)return;
   Thread t=new Thread(new ThreadGroup("slot-"+n),()->{
     try {
       Class.forName("sun.awt.SunToolkit").getMethod("createNewAppContext").invoke(null);
       main.getMethod("main",String[].class).invoke(null,(Object)new String[]{"--rms","file","--resizableDevice","240","320",game});
       EventQueue.invokeLater(()->{
         for(Frame f:Frame.getFrames()) if(f.isShowing()){
           f.setTitle("Slot "+n+" | "+f.getTitle());
           f.setLocation(((n-1)%3)*300,((n-1)/3)*440);
         }
       });
     } catch(Throwable ex){System.err.println("Launch failed for slot "+n);ex.printStackTrace();}
   },"slot-"+n);
   t.setContextClassLoader(cl);
   t.start();
 }
 public static void main(String[] args)throws Exception {
   urls=new URL[]{new File(args[0]).toURI().toURL()};
   boolean test=args[1].equals("--test");
   int max=Integer.parseInt(args[2]);
   if(!test) Toolkit.getDefaultToolkit();
   for(int n=1;n<=max;n++){
     launch(n,args[1],test);
     if(!test)Thread.sleep(1000);
   }
   HashSet<Object> paths=new HashSet<>();
   for(ClassLoader cl:loaders)paths.add(cl.loadClass("org.microemu.app.Config").getMethod("getConfigPath").invoke(null));
   if(paths.size()!=max)throw new AssertionError("Config collision");
   System.out.println("Verified "+max+" distinct emulator config paths in one JVM");
 }
}
